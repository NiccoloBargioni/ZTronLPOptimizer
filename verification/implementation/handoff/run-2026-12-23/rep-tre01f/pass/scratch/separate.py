"""separate.py: the two measures that could tell the points apart, on all the models: least share of the allowance; distance beyond the ends as
written, (R) at the root run on, whole columns between their bounds, (P) in the part, whole numbers fixed, one round; at the point found, and the
least in its part with both ends asked at once."""
import sys, collections
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least
from judge import read
INF = tk.INF
def fixed_once(m, x):
    k = tk.Model(m.name, m.c, [v if w else l for v, w, l in zip(x, m.integer, m.l)], [v if w else u for v, w, u in zip(x, m.integer, m.u)], m.integer, m.rows)
    return least.run_on(k, 1)
def dist(X, E):
    l, u = E; return float(max([F(0)] + [a - v for a, v in zip(l, X) if a is not None] + [v - b for b, v in zip(u, X) if b is not None]))
def both(m, x, sets):
    C, cols = least.part(m, x); X = [F(v) for v in x]; G = [g + [F(0)] for g, _, _, _ in C]; h = [b - w * F(102, 100) - r for _, b, w, r in C]; low = F(0)
    for l, u in sets:
        for j in range(m.n):
            for e, s in ((l[j], 1), (u[j], -1)):
                if e is None: continue
                if m.integer[j]: low = max(low, s * (e - X[j]))
                else: g = [F(0)] * len(cols); g[cols.index(j)] = F(s); G.append(g + [F(1)]); h.append(s * e)
    G.append([F(0)] * len(cols) + [F(1)]); h.append(low); v, z = least.simplex(G, h, [0] * len(cols) + [1]); return None if v is None else float(v)
def row(m, x):
    X = [F(v) for v in x]; R, P = least.run_on(m, 60), fixed_once(m, x)
    return float(least.share(m, x)[0]), dist(X, R), dist(X, P), both(m, x, [R]), both(m, x, [R, P])
def show(name, L):
    if not L: return
    print("%s: %d models" % (name, len(L)))
    for k, t in enumerate(("least share of the allowance", "found point beyond root ends (R)", "found point beyond the part's ends (P)", "least beyond R in the part", "least beyond R and P in the part")):
        V = sorted((r[k] if r[k] is not None else float("inf"), n) for n, r in L); print("   %-42s from %.4g (%s) to %.4g (%s); next %.4g, %.4g" % (t, V[0][0], V[0][1], V[-1][0], V[-1][1], V[min(1, len(V) - 1)][0], V[max(0, len(V) - 2)][0]))
    sys.stdout.flush()
def pt(a): return [float(t) for t in a["x"].split(",")]
if __name__ == "__main__":
    A = read("decide.out"); S = gen.siblings()
    M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
    NINE = ["plantedmixed-%d" % k for k in (52, 63, 85, 155, 406, 772, 778, 793, 980)]; P6 = read("after6/planted.txt")
    show("set 2, the nine of the finding", [(n[13:], row(M[n], pt(P6[(n, "primal+det")]))) for n in NINE])
    show("set 1, the four", [(m.name, row(m, pt(A[(m.name, "primal+det")]))) for m in gen.FOUR])
    for f in sys.argv[1:]:
        old, new = read("before/" + f), read("after6/" + f); L = []
        for key in new:
            if key not in old or not new[key]["full"].startswith("optimal") or key[0] not in M: continue
            a, b = old[key], new[key]
            if b["obj"] is None or abs((1e99 if a["obj"] is None else a["obj"]) - b["obj"]) <= 1e-6 * max(1, abs(b["obj"])): continue
            L.append((key[0].replace("plantedmixed-", ""), row(M[key[0]], pt(b))))
        show("moved, " + f, L)
    wrong = [k for k, s in enumerate(S) if abs(float(A[("sib-%d" % k, "primal+det")]["obj"]) - gen.optimum(s)) > 1e-5 * max(1, abs(gen.optimum(s)))]
    show("wrong siblings of 1305", [("%d:%s" % (k, "/".join(map(str, S[k]))), row(gen.sibling(k, S[k]), pt(A[("sib-%d" % k, "primal+det")]))) for k in wrong])
    m = gen.FOUR[1]; V = tk.Model("variant", m.c, m.l[:4] + [-64.0], m.u, m.integer, m.rows + [(-4.0, INF, [(0, 10.0), (4, 1.0)])])
    print("variant (x4 >= -4 only where x0 = 0, by the row x4 + 10 x0 >= -4):", " ".join("%.4g" % v if v is not None else "none" for v in row(V, pt(A[(m.name, "primal+det")]))))
    tk.OPTS["default, no presolve"] = tk.OPTS["default"] + "presolve = off\n"
    for mode in ("default", "default, no presolve", "tight"): s, o, x = tk.highs(V, mode); print("   HiGHS", mode, s, o, None if x is None else x[:2])
