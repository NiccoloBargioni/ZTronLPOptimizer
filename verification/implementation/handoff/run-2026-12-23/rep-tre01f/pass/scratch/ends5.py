"""ends5.py: what a row reads of a column whose ends cross, six ways, on the models of both sides"""
import sys, math
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, separate, ends3, ends4
from ends import two_sum, two_prod, up, down, INF
from ends3 import beyond
T = 1e-6
def ends(m, way, sweeps=16, note=None):
    lo, hi = list(m.l), list(m.u); rlo, rhi = list(m.l), list(m.u); crossed = [False] * m.n; at = [[] for _ in range(m.n)]
    for i, (_, _, es) in enumerate(m.rows):
        for j, _ in es: at[j].append(i)
    side_of = [a > -INF or b < INF for a, b, _ in m.rows]; sweep = [i for i in range(m.m) if side_of[i]]; waiting = list(side_of)
    total = sum(len(es) for _, _, es in m.rows); work = sweeps * total; visits = 0; stop = None
    while sweep and stop is None:
        nxt = []
        for i in sweep:
            if work <= 0: stop = "work"
            if stop: break
            waiting[i] = False; rl, ru, es = m.rows[i]; work -= len(es); visits += len(es); moved = []
            for side, is_upper_side in ((ru, True), (rl, False)):
                if abs(side) == INF: continue
                high = low = size = 0.0; opened = 0; own = []
                for j, a in es:
                    x = rlo[j] if (a > 0) == is_upper_side else rhi[j]
                    if abs(x) == INF: opened += 1; own.append(None); continue
                    p, e = two_prod(a, x); high, lost = two_sum(high, p); low += e + lost; size += abs(p); own.append((p, e))
                if opened > 1 or not math.isfinite(size): continue
                count = len(es) + 2; doubt = count * count * 2.0 ** -104 * (size + abs(side))
                for (j, a), o in zip(es, own):
                    if opened != (1 if o is None else 0) or crossed[j]: continue
                    p, e = o or (0.0, 0.0)
                    s1, e1 = two_sum(side, -high); s2, e2 = two_sum(s1, p); q = (s2 + ((e1 + e2) + (e - low))) / a
                    pad = abs(q) * 2.0 ** -51 + doubt / abs(a)
                    if not math.isfinite(q) or not math.isfinite(pad): continue
                    upper = (a > 0) == is_upper_side
                    f = up(q + pad) if upper else down(q - pad)
                    if upper:
                        if not f < hi[j]: continue
                        old, other = hi[j], lo[j]; hi[j] = f; crossed[j] = f < other
                    else:
                        if not f > lo[j]: continue
                        old, other = lo[j], hi[j]; lo[j] = f; crossed[j] = f > other
                    if not crossed[j]:
                        if upper: rhi[j] = f
                        else: rlo[j] = f
                    elif way == "hull": rlo[j], rhi[j] = min(f, other), max(f, other)
                    elif way == "reach": rlo[j], rhi[j] = (other, min(old, other + T)) if upper else (max(old, other - T), other)
                    elif way == "row": rlo[j] = rhi[j] = f
                    elif way == "other": rlo[j] = rhi[j] = other
                    elif way == "line": rlo[j], rhi[j] = max(f, other) - T, min(f, other) + T
                    elif way == "old": rlo[j], rhi[j] = (other, old) if upper else (old, other)
                    if lo[j] - hi[j] > 2 * T: stop = "none left"; break
                    if abs(old - f) > 1e-9: moved.append(j)
                if stop: break
            for j in moved:
                for r in at[j]:
                    if side_of[r] and not waiting[r]: waiting[r] = True; nxt.append(r)
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), stop, sum(crossed)))
    return lo, hi
if __name__ == "__main__":
    from judge import read
    A = read("decide.out"); S = gen.siblings(); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}; pts = {}
    for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
        old, new = read("before/" + f), read("after-c2b3/" + f)
        for key, b in new.items():
            a = old[key]
            if b["obj"] is None or (a["obj"] is not None and abs(a["obj"] - b["obj"]) <= 1e-6 * max(1, abs(b["obj"]))): continue
            pts[(f,) + key] = separate.pt(b)
    wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
    for way in ("hull", "reach", "row", "other", "line", "old"):
        E = {}; N = []
        for m in M.values(): E[m.name] = ends(m, way, note=N)
        P = sorted((beyond(M[k[1]], x, E[k[1]]), k[1]) for k, x in pts.items()); W = {"alone": [], "beside": [], "chain": [], "chain, last place of x4 above": []}
        for k in wrong:
            m = gen.sibling(k, S[k]); x = separate.pt(A[("sib-%d" % k, "primal+det")])
            W["alone"].append(beyond(m, x, ends(m, way))); p = ends3.with_pair(m, "p"); W["beside"].append(beyond(p, x + [1.0, 1.0], ends(p, way)))
            c = ends4.in_chain(m, "c"); W["chain"].append(beyond(c, x + [1.0], ends(c, way)))
        print("%-6s moved: furthest %.4g (%s), beyond 1e-6 %d, 980 %.4g | wrong siblings from %s | sweeps %.2f, crossed %d, none left %d, work %d" % (
            way, P[-1][0], P[-1][1], sum(p[0] > 1e-6 for p in P), max(p[0] for p in P if p[1] == "plantedmixed-980"), ", ".join("%s %.4g" % (a, min(b)) for a, b in W.items() if b),
            sum(n[0] for n in N) / len(N), sum(n[2] > 0 for n in N), sum(n[1] == "none left" for n in N), sum(n[1] == "work" for n in N)))
