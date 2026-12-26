import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least, measure, separate
from fractions import Fraction as F
from judge import read
A = read("decide.out"); S = gen.siblings()
for m in gen.FOUR + [gen.sibling(k, S[k]) for k in (0, 342, 639, 1378)]:
    a = A[(m.name, "primal+det")]; x = separate.pt(a); X = [F(v) for v in x]; k = int(m.name[4:]) if m.name.startswith("sib") else None
    ms = measure.misses(m, x); s, o = least.share(m, x); R = least.run_on(m, 60)
    print("== %s %s answer %.10g; whole numbers %s" % (m.name, "" if k is None else "end/turn/scale/size %s, exact %.10g" % (S[k], gen.optimum(S[k])), a["obj"], [int(v) for v, w in zip(x, m.integer) if w]))
    print("   misses:", "; ".join("%s by %.4g (%.4f)" % (n, float(d), float(r)) for r, n, d, _, _, _ in ms[:9]), "... %d in all" % len(ms))
    print("   least share %.4g (largest absolute miss %.3g), value there %.8g" % (float(s), float(s) * 1e-7, float(o)))
    D = sorted([(float(l - v), "x%d >= %.10g%s" % (j, float(l), " whole" if m.integer[j] else ""), float(v)) for j, (l, v) in enumerate(zip(R[0], X)) if l is not None and l > v] + [(float(v - u), "x%d <= %.10g%s" % (j, float(u), " whole" if m.integer[j] else ""), float(v)) for j, (u, v) in enumerate(zip(R[1], X)) if u is not None and v > u], reverse=True)
    print("   beyond the root ends as written:", D[:4])
import collections
V = read("variant.out"); print(collections.Counter((a["warn"] or "-")[:150] for a in V.values()))
