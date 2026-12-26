"""ends2.py: as ends.py, but the run ends where two ends cross by more than their rounding (as M1 does: as written there is no point)."""
import sys, math
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least, separate
from ends import two_sum, two_prod, up, down, INF, beyond
def ends(m, sweeps=16, note=None, cross=True):
    lo, hi = list(m.l), list(m.u); at = [[] for _ in range(m.n)]
    for i, (_, _, es) in enumerate(m.rows):
        for j, _ in es: at[j].append(i)
    sweep = [i for i, (a, b, _) in enumerate(m.rows) if a > -INF or b < INF]; waiting = [False] * m.m
    for i in sweep: waiting[i] = True
    total = sum(len(es) for _, _, es in m.rows); work = sweeps * total; visits = 0; crossed = False
    while sweep and work > 0 and not crossed:
        nxt = []
        for i in sweep:
            if work <= 0 or crossed: break
            waiting[i] = False; rl, ru, es = m.rows[i]; work -= len(es); visits += len(es)
            for side, is_max in ((ru, False), (rl, True)):
                if abs(side) == INF: continue
                high = low = size = 0.0; opened = 0; own = []
                for j, a in es:
                    x = (hi[j] if (a > 0) == is_max else lo[j])
                    if abs(x) == INF: opened += 1; own.append(None); continue
                    p, e = two_prod(a, x); high, lost = two_sum(high, p); low += e + lost; size += abs(p); own.append((p, e))
                if not math.isfinite(size): continue
                count = len(es) + 2; doubt = count * count * 2.0 ** -104 * (size + abs(side))
                for (j, a), o in zip(es, own):
                    if opened > (1 if o is None else 0): continue
                    p, e = o or (0.0, 0.0)
                    s1, e1 = two_sum(side, -high); s2, e2 = two_sum(s1, p); q = s2 + ((e1 + e2) + (e - low)); end = q / a
                    if not math.isfinite(end): continue
                    pad = abs(end) * 2.0 ** -51 + doubt / abs(a); is_upper = (a > 0) != is_max
                    end = up(end + pad) if is_upper else down(end - pad)
                    old = hi[j] if is_upper else lo[j]
                    if (end < old) if is_upper else (end > old):
                        if is_upper: hi[j] = end
                        else: lo[j] = end
                        if lo[j] > hi[j]:
                            if note is not None: note.append((visits / max(1, total), False, True))
                            return lo, hi
                        if abs(old) == INF or abs(end - old) > max(1e-9, abs(end) * 2.0 ** -49):
                            for r in at[j]:
                                if not waiting[r] and (m.rows[r][0] > -INF or m.rows[r][1] < INF): waiting[r] = True; nxt.append(r)
                if crossed: break
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), work <= 0, crossed))
    return lo, hi
if __name__ == "__main__":
    from judge import read
    A = read("decide.out"); S = gen.siblings(); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
    def exact(m, x): E = least.run_on(m, 60); return separate.dist([F(v) for v in x], E)
    for m in gen.FOUR: x = separate.pt(A[(m.name, "primal+det")]); n = []; E = ends(m, note=n); print("  ", m.name, "%.6g / %.6g" % (beyond(m, x, E), exact(m, x)), "sweeps %.1f, limit %s, crossed %s" % n[0])
    seen = {}
    for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
        old, new = read("before/" + f), read("after6/" + f)
        for key, b in new.items():
            a = old.get(key)
            if a is None or key[0] not in M or b["obj"] is None or not b["full"].startswith("optimal"): continue
            if a["obj"] is None or abs(a["obj"] - b["obj"]) > 1e-6 * max(1, abs(b["obj"])): seen[(f, key)] = b
    P = []
    for (_, k), b in seen.items(): n = []; P.append((beyond(M[k[0]], separate.pt(b), ends(M[k[0]], note=n)), exact(M[k[0]], separate.pt(b)), k[0], n[0][2]))
    P.sort(); print("== moved:", len(P), "from", P[0], "to", P[-3:], "beyond 1e-6:", sum(p[0] > 1e-6 for p in P), "crossed", sum(p[3] for p in P)); print("   largest difference to fractions %.3g" % max(abs(p[0] - p[1]) for p in P))
    wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
    W = sorted((beyond(gen.sibling(k, S[k]), separate.pt(A[("sib-%d" % k, "primal+det")]), ends(gen.sibling(k, S[k]))), k) for k in wrong); print("== wrong siblings:", len(W), "from", W[:2], "to", W[-1], "within 1e-6:", sum(w[0] <= 1e-6 for w in W))
    N = []; [ends(m, note=N) for m in M.values()]; print("== all", len(N), "models: sweeps mean %.2f most %.1f, at the limit %d, crossed %d" % (sum(n[0] for n in N) / len(N), max(n[0] for n in N), sum(n[1] for n in N), sum(n[2] for n in N)))
