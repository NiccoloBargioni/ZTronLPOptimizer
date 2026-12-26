"""inpart.py: distance beyond the ends of the part as written (whole numbers fixed at the point's), run on until the ends cross or nothing
moves: at the point found, and the least of any point of the part that the rule admits, with the root ends beside."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least, separate, variant
from fractions import Fraction as F
from judge import read
def fixed(m, x): return tk.Model(m.name, m.c, [v if w else l for v, w, l in zip(x, m.integer, m.l)], [v if w else u for v, w, u in zip(x, m.integer, m.u)], m.integer, m.rows)
def row(m, x):
    X = [F(v) for v in x]; R, P = least.run_on(m, 60), least.run_on(fixed(m, x), 60); return separate.dist(X, R), separate.dist(X, P), separate.both(m, x, [R, P])
def show(name, L):
    print(name, len(L), "models")
    for k, t in enumerate(("found point beyond the root's ends", "found point beyond the part's ends, run on", "least in the part beyond either")):
        V = sorted((r[k] if r[k] is not None else float("inf"), n) for n, r in L); print("   %-46s from %.4g (%s) to %.4g (%s); next %.4g, %.4g" % (t, *V[0], *V[-1], V[min(1, len(V) - 1)][0], V[max(0, len(V) - 2)][0]))
    sys.stdout.flush()
A = read("decide.out"); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}; S = gen.siblings()
show("set 1, the four", [(m.name, row(m, separate.pt(A[(m.name, "primal+det")]))) for m in gen.FOUR])
seen = {}
for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
    old, new = read("before/" + f), read("after6/" + f)
    for key, b in new.items():
        a = old.get(key)
        if a is None or key[0] not in M or b["obj"] is None or not b["full"].startswith("optimal"): continue
        if a["obj"] is None or abs(a["obj"] - b["obj"]) > 1e-6 * max(1, abs(b["obj"])): seen[key[0]] = b
show("set 2, every model that moved", [(n, row(M[n], separate.pt(b))) for n, b in sorted(seen.items())])
wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
show("wrong siblings", [("%d" % k, row(gen.sibling(k, S[k]), separate.pt(A[("sib-%d" % k, "primal+det")]))) for k in wrong])
show("the same points on the variants", [("%d" % k, row(variant.variant(gen.sibling(k, S[k]), "v"), separate.pt(A[("sib-%d" % k, "primal+det")]))) for k in wrong])
