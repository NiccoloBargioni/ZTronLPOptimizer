import sys, collections
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, variant, narrower, least
from fractions import Fraction as F
from judge import read
S = gen.siblings(); A = read("variant.out"); tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"
def exact(m):
    """The exact optimum of the doubles as stored, over every whole choice: least violation 0, then min cost, by the exact LP."""
    best = None
    for x0 in range(int(m.l[0]), int(m.u[0]) + 1):
        for x1 in range(int(m.l[1]), int(m.u[1]) + 1):
            x = [x0, x1, 0, 0, 0]; C, cols = least.part(m, x)
            # min c x over the part: shift the cost to be non-negative through the bounds: min sum c_j x_j = sum over columns of c_j (x_j - far end) + const
            G = [g for g, _, _, _ in C]; h = [b for _, b, _, _ in C]; cost = [F(m.c[j]) for j in cols]
            sgn = [1 if c >= 0 else -1 for c in cost]; G2 = [[a * s for a, s in zip(g, sgn)] for g in G]
            v, z = least.simplex(G2, h, [abs(c) for c in cost])
            if v is None: continue
            v += sum(F(m.c[j]) * x[j] for j in (0, 1))
            if best is None or v < best[0]: best = (v, (x0, x1), [float(a * s) for a, s in zip(z, sgn)])
    return best
n = 0
for k, s in enumerate(S):
    a = A[("var-%d" % k, "primal+det")]; e = gen.optimum(s)
    if narrower.says(a["obj"], e) != "above": continue
    m = variant.variant(gen.sibling(k, s), "v%d" % k); b = exact(m); n += 1
    print(k, s, "formula %.10g" % e, "exact as stored", None if b is None else ("%.10g" % float(b[0]), b[1]), "| package %.10g at %s" % (a["obj"], a["x"][:60]), "| HiGHS", [("%s %.8g" % (t[0], t[1]) if t[1] is not None else t[0]) for t in (tk.highs(m, q)[:2] for q in ("default", "default, no presolve", "tight"))], flush=True)
