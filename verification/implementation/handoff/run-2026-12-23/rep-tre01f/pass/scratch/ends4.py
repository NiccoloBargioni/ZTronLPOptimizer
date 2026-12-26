"""ends4.py: as RootEnds.swift is to be: where two ends cross the run goes on, and a row reads that column as lying between its two ends.
It ends where a column has no value left within 1e-6 of both."""
import sys, math
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, gen, separate, ends3
from ends import two_sum, two_prod, up, down, INF
from ends2 import ends as ends_stop
from ends3 import beyond
T = 1e-6
def ends(m, sweeps=16, note=None):
    lo, hi = list(m.l), list(m.u); at = [[] for _ in range(m.n)]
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
                    x = min(lo[j], hi[j]) if (a > 0) == is_upper_side else max(lo[j], hi[j])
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
                        if not f < hi[j]: continue
                        step = hi[j] - f; hi[j] = f
                    else:
                        f = down(q - pad)
                        if not f > lo[j]: continue
                        step = f - lo[j]; lo[j] = f
                    if lo[j] - hi[j] > 2 * T: stop = "none left"; break
                    if step > 1e-9: moved.append(j)
                if stop: break
            for j in moved:
                for r in at[j]:
                    if side_of[r] and not waiting[r]: waiting[r] = True; nxt.append(r)
        sweep = nxt
    if note is not None: note.append((visits / max(1, total), stop, sum(a > b for a, b in zip(lo, hi))))
    return lo, hi
def in_chain(m, name, by=1e-13):
    """the contradiction in the chain itself: a row in front asks x4 to be a last place below its lower bound"""
    b = m.l[4]; rows = [(b * 1000.0 + 0.001 - by * 1000.0, b * 1000.0 + 0.001 - by * 1000.0, [(4, 1000.0), (5, 0.001)])]
    return tk.Model(name, list(m.c) + [0.0], list(m.l) + [1.0], list(m.u) + [1.0], list(m.integer) + [False], rows + list(m.rows))
if __name__ == "__main__":
    from judge import read
    A = read("decide.out"); S = gen.siblings(); M = {m.name: m for f in ("plantedmixed", "hostile") for m in tk.read_models("models/%s.txt" % f)}
    for m in gen.FOUR:
        x = separate.pt(A[(m.name, "primal+det")]); n = []; p = ends3.with_pair(m, "p"); xp = x + [1.0, 1.0]
        print("  ", m.name, "%.6g (with the stop %.6g)" % (beyond(m, x, ends(m, note=n)), beyond(m, x, ends_stop(m))), n[0], "| beside a contradiction: %.6g (with the stop %.6g)" % (beyond(p, xp, ends(p)), beyond(p, xp, ends_stop(p))))
    P = []; dif = 0
    for f in ("planted.txt", "plantednr.txt", "hostile.txt"):
        old, new = read("before/" + f), read("after-c2b3/" + f)
        for key, b in new.items():
            a = old[key]
            if b["obj"] is None or (a["obj"] is not None and abs(a["obj"] - b["obj"]) <= 1e-6 * max(1, abs(b["obj"]))): continue
            m = M[key[0]]; x = separate.pt(b); P.append((beyond(m, x, ends(m)), beyond(m, x, ends_stop(m)), key[0], f))
    P.sort(); print("== moved:", len(P), "furthest", P[-1], "beyond 1e-6:", sum(v[0] > 1e-6 for v in P), "further than with the stop:", sorted({v[2] + " %.3g > %.3g" % v[:2] for v in P if v[0] > v[1] + 1e-9})[:12])
    wrong = [k for k, s in enumerate(S) if A[("sib-%d" % k, "primal+det")]["obj"] < gen.optimum(s) - 1e-5 * max(1, abs(gen.optimum(s)))]
    W = []; W2 = []; W3 = []
    for k in wrong:
        m = gen.sibling(k, S[k]); x = separate.pt(A[("sib-%d" % k, "primal+det")]); p = ends3.with_pair(m, "p"); c = in_chain(m, "c")
        W.append(beyond(m, x, ends(m))); W2.append(beyond(p, x + [1.0, 1.0], ends(p))); W3.append(beyond(c, x + [1.0], ends(c)))
    print("== wrong siblings:", len(W), "from %.4g" % min(W), "| beside a contradiction from %.4g" % min(W2), "| one in the chain from %.4g" % min(W3))
    N = []; same = []
    for m in M.values():
        a = ends(m, note=N); q = []; b = ends_stop(m, note=q); same.append(a == b)
    print("== all", len(N), "models: sweeps mean %.2f, at the limit %d, crossed %d, none left %d; same ends as with the stop %d" % (sum(n[0] for n in N) / len(N), sum(n[1] == "work" for n in N), sum(n[2] > 0 for n in N), sum(n[1] == "none left" for n in N), sum(same)))
    for name in ("own", "healthy"):
        try: L = tk.read_models("models/%s.txt" % name)
        except Exception as e: print(name, e); continue
        N = []; same = sum(ends(m, note=N) == ends_stop(m) for m in L); print("==", name, len(L), "same ends", same, "crossed", sum(n[2] > 0 for n in N), "none left", sum(n[1] == "none left" for n in N))
