"""ends6.py: as RootEnds.swift is to be. An end that crosses its column's other one by at most 1e-9 meets it; where two ends cross by more, a row
reads the column where the line lets it lie, 1e-6 beyond both; the run ends where a column has no value left within the line."""
import sys, math
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, separate, ends3, ends4
from ends import two_sum, two_prod, up, down, INF
from ends2 import ends as ends_stop
from ends3 import beyond
T, STEP = 1e-6, 1e-9
def ends(m, sweeps=16, note=None, clamp=True):
    lo, hi = list(m.l), list(m.u); at = [[] for _ in range(m.n)]
    for i, (_, _, es) in enumerate(m.rows):
        for j, _ in es: at[j].append(i)
    side_of = [a > -INF or b < INF for a, b, _ in m.rows]; sweep = [i for i in range(m.m) if side_of[i]]; waiting = list(side_of)
    total = sum(len(es) for _, _, es in m.rows); work = sweeps * total; visits = 0; stop = None; met = 0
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
                    r = T if lo[j] > hi[j] else 0.0
                    x = lo[j] - r if (a > 0) == is_upper_side else hi[j] + r
                    if abs(x) == INF: opened += 1; own.append(None); continue
                    p, e = two_prod(a, x); high, lost = two_sum(high, p); low += e + lost; size += abs(p); own.append((p, e))
                if opened > 1 or not math.isfinite(size): continue
                count = len(es) + 2; doubt = count * count * 2.0 ** -104 * (size + abs(side))
                for (j, a), o in zip(es, own):
                    if opened != (1 if o is None else 0): continue
                    p, e = o or (0.0, 0.0)
                    s1, e1 = two_sum(side, -high); s2, e2 = two_sum(s1, p); q = (s2 + ((e1 + e2) + (e - low))) / a
                    pad = abs(q) * 2.0 ** -51 + doubt / abs(a)
                    if not math.isfinite(q) or not math.isfinite(pad): continue
                    if (a > 0) == is_upper_side:
                        f = up(q + pad)
                        if clamp and lo[j] - STEP <= f < lo[j]: f = lo[j]; met += 1
                        if not f < hi[j]: continue
                        step = hi[j] - f; hi[j] = f
                    else:
                        f = down(q - pad)
                        if clamp and hi[j] < f <= hi[j] + STEP: f = hi[j]; met += 1
                        if not f > lo[j]: continue
                        step = f - lo[j]; lo[j] = f
                    if lo[j] - hi[j] > 2 * T: stop = "none left"; break
                    if step > STEP: moved.append(j)
                if stop: break
            for j in moved:
                for r in at[j]:
                    if side_of[r] and not waiting[r]: waiting[r] = True; nxt.append(r)
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), stop, sum(a > b for a, b in zip(lo, hi)), met))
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
    for clamp in (True, False):
        E = {}; N = []
        for m in M.values(): E[m.name] = ends(m, note=N, clamp=clamp)
        P = sorted((beyond(M[k[1]], x, E[k[1]]), k[1]) for k, x in pts.items()); W = {"alone": [], "beside": [], "in the chain": []}
        for k in wrong:
            m = gen.sibling(k, S[k]); x = separate.pt(A[("sib-%d" % k, "primal+det")])
            W["alone"].append(beyond(m, x, ends(m, clamp=clamp))); p = ends3.with_pair(m, "p"); W["beside"].append(beyond(p, x + [1.0, 1.0], ends(p, clamp=clamp)))
            c = ends4.in_chain(m, "c"); W["in the chain"].append(beyond(c, x + [1.0], ends(c, clamp=clamp)))
        print("meets", clamp, "| moved: furthest %.4g (%s), beyond 1e-6 %d, 980 %.4g | wrong siblings from %s | sweeps %.2f, crossed %d, none left %d, work %d, met %d" % (
            P[-1][0], P[-1][1], sum(p[0] > 1e-6 for p in P), max(p[0] for p in P if p[1] == "plantedmixed-980"), ", ".join("%s %.4g" % (a, min(b)) for a, b in W.items()),
            sum(n[0] for n in N) / len(N), sum(n[2] > 0 for n in N), sum(n[1] == "none left" for n in N), sum(n[1] == "work" for n in N), sum(n[3] > 0 for n in N)))
    for name in ("own", "healthy"):
        L = tk.read_models("models/%s.txt" % name); N = []; same = sum(ends(m, note=N) == ends_stop(m) for m in L)
        print("==", name, len(L), "same ends as with the stop", same, "crossed", sum(n[2] > 0 for n in N), "none left", sum(n[1] == "none left" for n in N), "met", sum(n[3] > 0 for n in N))
    for m in gen.FOUR:
        x = separate.pt(A[(m.name, "primal+det")]); p = ends3.with_pair(m, "p"); print("  ", m.name, "%.6g beside a contradiction %.6g" % (beyond(m, x, ends(m)), beyond(p, x + [1.0, 1.0], ends(p))))
    d = tk.Model("d", [0.0] * 3, [1.0, 1.0, 0.0], [5.0, 5.0, 1e6], [False] * 3, [(0.3, 0.3, [(0, 0.1), (1, 0.2)]), (-INF, 0.0, [(0, -1000.0), (2, 1.0)])])
    print("0.1 x + 0.2 y = 0.3, z <= 1000 x:", ends(d), "without the meeting", ends(d, clamp=False), "with the stop", ends_stop(d))
