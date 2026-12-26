"""ends3.py: as ends2.py, but a crossing does not end the run: the column keeps the crossed ends for the line and moves no more, and the rows
read it between the end that was there and the reach before it."""
import sys, math
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, least, separate
from ends import two_sum, two_prod, up, down, INF
from ends2 import ends as ends_stop
T = 1e-6
def ends(m, sweeps=16, note=None):
    lo, hi = list(m.l), list(m.u); rlo, rhi = list(m.l), list(m.u); crossed = [False] * m.n; at = [[] for _ in range(m.n)]
    for i, (_, _, es) in enumerate(m.rows):
        for j, _ in es: at[j].append(i)
    side_of = [a > -INF or b < INF for a, b, _ in m.rows]; sweep = [i for i in range(m.m) if side_of[i]]; waiting = list(side_of)
    total = sum(len(es) for _, _, es in m.rows); work = sweeps * total; visits = 0; stop = False
    while sweep and not stop:
        nxt = []
        for i in sweep:
            if work <= 0 or stop: stop = True; break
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
                    if (a > 0) == is_upper_side:
                        f = up(q + pad)
                        if not f < hi[j]: continue
                        old = rhi[j]; hi[j] = f; crossed[j] = f < lo[j]; rhi[j] = min(old, lo[j] + T) if crossed[j] else f; step = old - rhi[j]
                    else:
                        f = down(q - pad)
                        if not f > lo[j]: continue
                        old = rlo[j]; lo[j] = f; crossed[j] = f > hi[j]; rlo[j] = max(old, hi[j] - T) if crossed[j] else f; step = rlo[j] - old
                    if lo[j] - hi[j] > 2 * T: stop = True; break
                    if step > 1e-9: moved.append(j)
                if stop: break
            for j in moved:
                for r in at[j]:
                    if side_of[r] and not waiting[r]: waiting[r] = True; nxt.append(r)
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), work <= 0, sum(crossed), stop and work > 0))
    return lo, hi
def beyond(m, x, E):
    lo, hi = E; return max([0.0] + [float(F(a) - F(v)) for a, v in zip(lo, x) if a > -INF] + [float(F(v) - F(b)) for b, v in zip(hi, x) if b < INF])
def with_pair(m, name):
    """a contradiction in the last places of an equation beside the model, its rows first: 1000 y + 0.001 z = 1000.001 with y and z fixed at 1"""
    n = m.n; rows = [(1000.001, 1000.001, [(n, 1000.0), (n + 1, 0.001)])]
    return tk.Model(name, list(m.c) + [0.0, 0.0], list(m.l) + [1.0, 1.0], list(m.u) + [1.0, 1.0], list(m.integer) + [False, False], rows + list(m.rows))
if __name__ == "__main__":
    from judge import read
    A = read("decide.out"); S = gen.siblings(); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
    for m in gen.FOUR:
        x = separate.pt(A[(m.name, "primal+det")]); n = []; p = with_pair(m, "p"); xp = x + [1.0, 1.0]
        print("  ", m.name, "%.6g, with the stop %.6g" % (beyond(m, x, ends(m, note=n)), beyond(m, x, ends_stop(m))), n[0], "| beside a contradiction: %.6g, with the stop %.6g" % (beyond(p, xp, ends(p)), beyond(p, xp, ends_stop(p))))
    P = {}
    for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
        old, new = read("before/" + f), read("after-c2b3/" + f)
        for key, b in new.items():
            a = old[key]
            if b["obj"] is None or (a["obj"] is not None and abs(a["obj"] - b["obj"]) <= 1e-6 * max(1, abs(b["obj"]))): continue
            m = M[key[0]]; x = separate.pt(b); P[(f, key)] = (beyond(m, x, ends(m)), beyond(m, x, ends_stop(m)), key[0])
    V = sorted(P.values()); print("== moved:", len(V), "furthest", V[-1], "beyond 1e-6:", sum(v[0] > 1e-6 for v in V), "further than with the stop:", sorted({v[2] + " %.3g > %.3g" % v[:2] for v in V if v[0] > v[1] + 1e-9})[:12])
    wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
    W = []; W2 = []; W3 = []
    for k in wrong:
        m = gen.sibling(k, S[k]); x = separate.pt(A[("sib-%d" % k, "primal+det")]); p = with_pair(m, "p"); W.append(beyond(m, x, ends(m))); W2.append(beyond(p, x + [1.0, 1.0], ends(p))); W3.append(beyond(p, x + [1.0, 1.0], ends_stop(p)))
    print("== wrong siblings:", len(W), "from %.4g" % min(W), "| beside a contradiction from %.4g; with the stop from %.4g, within the line %d" % (min(W2), min(W3), sum(w <= 1e-6 for w in W3)))
    N = []; [ends(m, note=N) for m in M.values()]; print("== all", len(N), "models: sweeps mean %.2f, at the limit %d, with a crossed column %d, stopped as empty %d" % (sum(n[0] for n in N) / len(N), sum(n[1] for n in N), sum(n[2] > 0 for n in N), sum(n[3] for n in N)))
