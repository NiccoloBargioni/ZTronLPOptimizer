# Amendment after the checks of amend_prp01_precheck.py and of the defect tests (orchestrator,
# 2026-12-03): E′ in constant time per entry (D-L), D-B's clause in the tighten bullet, the D-I
# wording, the references to rule 6 and to the incumbent rule, the crossover of the initializer's
# reading, and the incumbent rule's open questions in §13.17.
import io, json, datetime
P = "/Users/admin/Documents/ZTronLPOptimizer/SPECIFICATION-v0.2.md"
J = "/Users/admin/Documents/ZTronLPOptimizer/verification/implementation/STEPS.jsonl"
src = io.open(P, encoding="utf-8").read()
def rep(old, new, count=1):
    global src
    assert src.count(old) == count, (old[:70], src.count(old))
    src = src.replace(old, new)

# ---- §8.2, tighten bullet: no integer bound with an invalid integrality tolerance (D-B) ---------
rep("""- `tighten(row:)`: the bound rule M1 of §7.3 for every column of the row, integer columns
  rounded inward with `Tolerances.integrality`, a bound replaced when it improves by more
""", """- `tighten(row:)`: the bound rule M1 of §7.3 for every column of the row, integer columns
  rounded inward with `Tolerances.integrality` (no integer bound is taken when that tolerance
  is negative, not finite, or 0.5 or more), a bound replaced when it improves by more
""")

# ---- §8.2, the promise: the incumbent rule is §4.1's; E′ in constant time per entry (D-L) -------
rep("admits (§9.5), the rule as `IncumbentRule.admits` computes it in doubles:",
    "admits (§4.1), the rule as `IncumbentRule.admits` computes it in doubles:")
rep("""its mirrors. Nothing is clamped and nothing is fixed for a crossing: a bound that passes
  the column's other bound is set as it is, and `propagate` judges the column.
""", """its mirrors. E′ is taken in constant time per entry, so that one `tighten` stays
  O(row length): E's sums over the row, kept those of the bounds the activities use as
  bounds are set, less the entry's own terms, each subtraction rounded upward (PRP-01.4).
  Nothing is clamped and nothing is fixed for a crossing: a bound that passes the column's
  other bound is set as it is, and `propagate` judges the column.
""")

# ---- §8.2, the initializer's reading: the crossover depends on t; rule 6 is v0.1's -------------
rep("""With t ≥ 1e-6 and |b| below 4·10⁵ this is rule 6 of §5.3; from about 4.05·10⁵ the rule's
  τ + r·|b| is the wider, and from 4.5·10¹¹ it passes a whole unit, even for an integral
  bound. The working bounds the initializer gives an integer column are integers.
""", """With t ≥ 1e-6 and |b| below 4·10⁵ this is rule 6 of v0.1 §5.3; the rule's τ + r·|b| is
  the wider from |b| = (t − τ)/r on (about 4.05·10⁵ at t = 1e-6), and from 4.5·10¹¹ it
  passes a whole unit, even for an integral bound. The working bounds the initializer gives
  an integer column are integers.
""")
rep("rule 6 of §5.3", "rule 6 of v0.1 §5.3", count=3)

# ---- PRP-01.4: E′ in constant time per entry (D-L); the incumbent rule's reference; D-I wording
rep("r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's of §9.5);",
    "r = `LinearPropagator.roundoff` = 1e4 × ulp(1), the incumbent rule's, §4.1);")
rep("`rowAllowance(row:atMinimum:without:)` gives E in one pass over the row's stored entries (`without:` leaves one entry out; `nil` sums all, PRP-01.5).",
    "`rowAllowance(row:atMinimum:without:)` gives E in one pass over the row's stored entries (`without:` leaves one entry out; `nil` sums all, PRP-01.5). `tighten` takes E′ in constant time per entry, so that one call stays O(row length) (summed once per entry, a row of 4·10⁴ entries takes minutes): it sums E's terms once at the start of the call, upward, with its infinite terms counted; as it sets a bound it takes the column's old terms out (rounded down) and puts its new ones in (rounded up), so that the sums are those of the bounds the activities use; and E′ is the sums less the entry's own terms (each term rounded down, the difference up), infinite while another entry has an infinite term. E′ so taken is at least the exact sum, as the one-pass value is; the two may differ in their last places, and `impliedBounds(row:entry:)` may take either.")
rep("give 3 and leave the queue empty (their implied values with the allowance, 2.9999996 and 3.0000004, lie outside 3), while `x ≥ 3.0000001` gives 3 and queues the row (its implied value with the allowance is 2.99999999998, inside which 3 lies).",
    "give 3 and leave the queue empty (3 lies outside their implied values with the allowance, 2.9999996 and 3.0000004), while `x ≥ 3.0000001` gives 3 and queues the row (its implied value with the allowance is 2.99999999998, and 3 lies strictly inside it).")

# ---- PRP-01.8: the incumbent rule's reference ----------------------------------------------------
rep("(the rule of §9.5 written again in the test: it lives in another module)",
    "(the rule of §4.1, `IncumbentRule.admits`, written again in the test: it lives in another module)")

# ---- §13.17: the incumbent rule's own open questions (D-A, D-E, D-H) ----------------------------
rep("""   Idiot crash, not from the thesis. Should the thesis be read before CRA-01 starts?
""", """   Idiot crash, not from the thesis. Should the thesis be read before CRA-01 starts?
9. **Three blind spots of `IncumbentRule.admits`**, found by the check of the propagator's rule
   (`verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md`). It adds a row term
   by term in doubles, so on a long row its verdict carries a rounding of up to about
   n·2⁻⁵³ of the row's Σ|a_ij·x_j| (the propagator covers it with γ_i, §8.2; a compensated
   sum inside `admits` would remove it); it admits a point at which a row's Σ|a_ij·x_j|
   overflows, since its slack is then infinite; and for a column whose lower bound is +∞ or
   upper bound −∞ it computes ∞ − ∞ and admits every value. Should `admits` be tightened, or
   do these three stay outside every promise (§8.2 says so for the propagator)?
""")

io.open(P, "w", encoding="utf-8").write(src)
line = {"step": "PRP-01.6", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "text": "Amendment after the checks of the previous amendment (1 checker, pass, 7 minor findings) and of the defect tests (2 checkers in their own clones, pass, 12 minor findings), all on Opus 5.5 at the owner's request. D-L (orchestrator): tighten takes E′ in constant time per entry from E's sums over the row, kept current as bounds are set, less the entry's own terms, each subtraction rounded upward; summed once per entry, the H-A row of 41,001 entries made one tighten O(n²), minutes at -Onone, and MIPLIB rows are longer still; E′ so taken is at least the exact sum, so nothing is refused. §8.2's tighten bullet gains D-B's clause (no integer bound with an integrality tolerance that is negative, not finite, or 0.5 or more). PRP-01.4's D-I wording was inverted (3 lies outside the implied values, not they outside 3). References: rule 6 is v0.1 §5.3's (this spec's §5.3 is Solves), and the incumbent rule is §4.1's (§9.5 is Unbounded integer problems); the initializer's crossover is (t − τ)/r, about 4.05·10⁵ at t = 1e-6 only. §13.17 gains item 9, the three blind spots of IncumbentRule.admits that D-A, D-E and D-H leave open. Lint run after this script."}
with io.open(J, "a", encoding="utf-8") as f:
    f.write(json.dumps(line, ensure_ascii=False, separators=(",", ":")) + "\n")
print("amended")
