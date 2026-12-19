# Two corrections reported by the author of PRP-01.7 (Fable 5.2 · xhigh, 2026-12-17), text only:
# - amend_prp01_round2_fix5.py (its point 2) said that the factor 3r + γ_i times a finite magnitude
#   sum can overflow. It cannot: the factor is about 6.7e-12 and reaches 1 only near 2^52
#   entries. What can overflow at a finite τ > 0, besides the τ part's two products, is the τ part
#   plus the magnitude part.
# - §8.2 said that the lock counts count rows; row PRP-01.7 counts entries, which differs where a
#   row holds a column twice.
#   usage: python3 -I <this file> check | write
import datetime, io, json, sys
R = "/Users/admin/Documents/ZTronLPOptimizer/"
P = R + "SPECIFICATION-v0.2.md"
D = R + "verification/implementation/handoff/DECISIONS-PRP-01-fix-pass.md"
J = R + "verification/implementation/STEPS.jsonl"
text = {p: io.open(p, encoding="utf-8").read() for p in (P, D)}
def rep(path, old, new):
    assert text[path].count(old) == 1, (old[:70], text[path].count(old))
    text[path] = text[path].replace(old, new)
rep(P, """  τ), or when a product with one of the two factors overflows at a finite τ > 0 (the factor
  times τ, or that times S) or at any finite τ (the factor times Σ |a_ij·b_j|); at
  τ = −∞""", """  τ), or when at a finite τ > 0 a product of the τ part overflows (its factor times τ, or
  that times S) or the τ part plus the magnitude part does; at
  τ = −∞""")
rep(D, """any such τ), or when a product with one of the two factors overflows at a
finite τ > 0 (the factor times τ, or that times S) or at any finite τ (the factor times the
magnitude sum; CR3-m2: on x0 + x1 ≤ 1""", """any such τ), or when at a finite τ > 0 a product of the τ part overflows (its
factor times τ, or that times S) or the τ part plus the magnitude part does (the magnitude
part's own product cannot, its factor being far below 1; CR3-m2: on x0 + x1 ≤ 1""")
rep(D, "the corners where E is +∞ name a\nproduct with a factor that overflows (CR3-m2);", "the corners where E is +∞ name the\noverflows of the τ part (CR3-m2);")
rep(P, """**Locks.** `CompiledLP.lockCounts()` gives, for each column, the number of rows that raising
it can violate and the number that lowering it can violate.""", """**Locks.** `CompiledLP.lockCounts()` gives, for each column, the number of its entries in rows
that raising it can violate and the number in rows that lowering it can violate (the number of
rows, except where a row holds the column twice: each entry then counts by its own sign).""")
note = ("Author's report (Fable 5.2 · xhigh, 160,287 tokens, 10.1 minutes, with the leftovers of the pause of 2026-12-04: the helper `keeps` skips "
        "only a missing bound, red on the first two builds as before (54 and 12 issues); the documentation of NaN bounds and of the corners where "
        "E is +∞). Two corrections of the text: the factor 3r + γ_i times a finite magnitude sum cannot overflow, as the wording pass of the "
        "same day had said (§8.2), and the lock counts count entries, not rows (§8.2 against the row).")
if sys.argv[1:] == ["write"]:
    for p, s in text.items(): io.open(p, "w", encoding="utf-8").write(s)
    with io.open(J, "a", encoding="utf-8") as f:
        f.write(json.dumps({"step": "PRP-01.7", "event": "note", "time": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "text": note}, ensure_ascii=False) + "\n")
    print("written")
else:
    print("ok, nothing written")
