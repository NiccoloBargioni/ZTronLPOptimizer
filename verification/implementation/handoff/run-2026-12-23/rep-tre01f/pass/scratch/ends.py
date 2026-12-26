"""ends.py: the ends as the Swift code will compute them (doubles, the sums in twice the working precision, rounded outward, a queue of rows,
crossed ends kept for the line and read as the box between them by the other rows), against M1 in fractions (least.run_on)."""
import sys, math
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least
INF = tk.INF
up = lambda v: math.nextafter(v, INF); down = lambda v: math.nextafter(v, -INF)
def two_sum(a, b): s = a + b; t = s - a; return s, (a - (s - t)) + (b - t)
def two_prod(a, b): p = a * b; return p, float(F(a) * F(b) - F(p))
def ends(m, sweeps=16, note=None):
    lo, hi = list(m.l), list(m.u); at = [[] for _ in range(m.n)]
    for i, (_, _, es) in enumerate(m.rows):
        for j, _ in es: at[j].append(i)
    sweep = [i for i, (a, b, _) in enumerate(m.rows) if a > -INF or b < INF]; waiting = [False] * m.m
    for i in sweep: waiting[i] = True
    total = sum(len(es) for _, _, es in m.rows); work = sweeps * total; visits = 0
    while sweep and work > 0:
        nxt = []
        for i in sweep:
            if work <= 0: break
            waiting[i] = False; rl, ru, es = m.rows[i]; work -= len(es); visits += len(es)
            terms = []
            for j, a in es:
                l, u = (lo[j], hi[j]) if lo[j] <= hi[j] else (hi[j], lo[j])
                terms.append((j, a, l if a > 0 else u, u if a > 0 else l))       # column, entry, where the term is least, where it is largest
            new = []
            for side, which in ((ru, 2), (rl, 3)):
                if abs(side) == INF: continue
                high = low = size = 0.0; opened = 0; own = []
                for t in terms:
                    x = t[which]
                    if abs(x) == INF: opened += 1; own.append(None); continue
                    p, e = two_prod(t[1], x); high, lost = two_sum(high, p); low += e + lost; size += abs(p); own.append((p, e))
                count = len(terms) + 2; doubt = count * count * 2.0 ** -104 * (size + abs(side))
                for t, o in zip(terms, own):
                    if opened > (1 if o is None else 0): continue
                    p, e = o or (0.0, 0.0); a = t[1]
                    s1, e1 = two_sum(side, -high); s2, e2 = two_sum(s1, p); q = s2 + ((e1 + e2) + (e - low)); end = q / a
                    if not math.isfinite(end) or not math.isfinite(size): continue
                    pad = abs(end) * 2.0 ** -51 + doubt / abs(a); is_upper = (a > 0) == (which == 2)
                    new.append((t[0], is_upper, up(end + pad) if is_upper else down(end - pad)))
            for j, is_upper, e in new:
                old = hi[j] if is_upper else lo[j]
                if (e < old) if is_upper else (e > old):
                    if is_upper: hi[j] = e
                    else: lo[j] = e
                    if abs(old) == INF or abs(e - old) > abs(e) * 2.0 ** -49:
                        for r in at[j]:
                            if not waiting[r] and (m.rows[r][0] > -INF or m.rows[r][1] < INF): waiting[r] = True; nxt.append(r)
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), work <= 0))
    return lo, hi
def beyond(m, x, E):
    lo, hi = E; return max([0.0] + [float(F(a) - F(v)) for a, v in zip(lo, x) if a > -INF] + [float(F(v) - F(b)) for b, v in zip(hi, x) if b < INF])
if __name__ == "__main__":
    import separate
    from judge import read
    A = read("decide.out"); S = gen.siblings(); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
    def exact(m, x): E = least.run_on(m, 60); return separate.dist([F(v) for v in x], E)
    print("== the four: beyond the ends by the prototype / in fractions; the ends of the head")
    for m in gen.FOUR: x = separate.pt(A[(m.name, "primal+det")]); n = []; E = ends(m, note=n); print("  ", m.name, "%.6g / %.6g" % (beyond(m, x, E), exact(m, x)), "sweeps %.1f, stopped by the limit: %s" % n[0])
    lo, hi = ends(gen.FOUR[3]); print("   62572 x1 >= %.9f (exact %.9f); 29680 x2 >= %.12f" % (lo[1], float(least.run_on(gen.FOUR[3], 60)[0][1]), ends(gen.FOUR[2])[0][2]))
    seen = {}
    for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
        old, new = read("before/" + f), read("after6/" + f)
        for key, b in new.items():
            a = old.get(key)
            if a is None or key[0] not in M or b["obj"] is None or not b["full"].startswith("optimal"): continue
            if a["obj"] is None or abs(a["obj"] - b["obj"]) > 1e-6 * max(1, abs(b["obj"])): seen[(f, key)] = b
    P = sorted((beyond(M[k[0]], separate.pt(b), ends(M[k[0]])), k[0]) for (_, k), b in seen.items()); print("== points of moved models:", len(P), "searches, from", P[0], "to", P[-3:], "beyond 1e-6:", sum(p[0] > 1e-6 for p in P))
    wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
    W = sorted((beyond(gen.sibling(k, S[k]), separate.pt(A[("sib-%d" % k, "primal+det")]), ends(gen.sibling(k, S[k]))), k) for k in wrong); print("== wrong siblings:", len(W), "from", W[:2], "to", W[-1], "within 1e-6:", sum(w[0] <= 1e-6 for w in W))
