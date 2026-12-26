"""crossed14.py: the planted points of the 1,000 mixed models (as ReviewTRE01Step3.planted makes them), against the ends with the stop at a
crossing (build 3) and without it (build 4): which are within 1e-6 and which beyond, and what the ones that changed have in common."""
import sys
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk, ends6
import endsb3 as ends2
from fractions import Fraction as F
from ends import INF
MASK = (1 << 64) - 1
class Rng:
    def __init__(self, seed): self.s = (seed + 0x9E3779B97F4A7C15) & MASK
    def next(self):
        self.s = (self.s + 0x9E3779B97F4A7C15) & MASK; z = self.s
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK; z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK; return z ^ (z >> 31)
    def uniform(self): return float(self.next() >> 11) * (1.0 / 9007199254740992.0)
    def within(self, a, b): return a + (b - a) * self.uniform()
    def chance(self, p): return self.uniform() < p
    def integer(self, a, b):
        d = b - a + 1; m = self.next() * d
        if (m & MASK) < d:
            t = ((1 << 64) - d) % d
            while (m & MASK) < t: m = self.next() * d
        return a + (m >> 64)
def planted(seed, mixed=True, edge=0.9):
    r = Rng(seed); n = 5 + r.integer(0, 3); m = 3 + r.integer(0, 3); tau = 1e-7; integers = []; l = []; u = []; z = []
    for j in range(n):
        a = float(r.integer(-2, 1)); b = a + float(r.integer(1, 3))
        if not mixed or r.chance(0.5): integers.append(j); z.append(float(r.integer(int(a), int(b))))
        else:
            k = r.integer(0, 3); z.append(a - edge * tau if k == 0 else b + edge * tau if k == 1 else r.within(a, b))
        l.append(a); u.append(b)
    rows = []
    for _ in range(m):
        scale = [1.0, 1, 1, 1e-3, 1e3, 1e6][r.integer(0, 5)]; es = []
        for j in range(n):
            if not r.chance(0.6): continue
            whole = float(r.integer(1, 9)); whole *= 1 if r.chance(0.5) else -1
            es.append((j, (whole * r.within(0.7, 1.3) if mixed else whole) * scale))
        if not es: es = [(0, scale)]
        act = 0.0
        for j, a in es: act += a * z[j]
        unit = min(1, max(abs(a) for _, a in es)); k = r.integer(0, 4)
        if k == 0: rows.append((act, act, es))
        elif k == 1: s = act + (1 if r.chance(0.5) else -1) * edge * tau * unit; rows.append((s, s, es))
        elif k == 2: rows.append((-INF, act - edge * tau * unit, es))
        elif k == 3: rows.append((act + edge * tau * unit, INF, es))
        else: low = act - r.uniform() * 3 * scale; rows.append((low, act + r.uniform() * 3 * scale, es))
    return rows, l, u, integers, z
M = {m.name: m for m in tk.read_models("models/plantedmixed.txt")}; same = 0; P = {}
for s in range(1, 1001):
    rows, l, u, ints, z = planted(s); m = M["plantedmixed-%d" % s]; same += [(a, b, sorted(e)) for a, b, e in rows] == [(a, b, sorted(e)) for a, b, e in m.rows] and l == list(m.l) and u == list(m.u); P[s] = z
print("models as the package made them:", same, "of 1000")
def dist(m, x, E):
    """the furthest beyond an end, with its column; roundoff left aside as in hold() only for continuous ones"""
    best = (0.0, None, None)
    for j, v in enumerate(x):
        for e, d in ((E[0][j], E[0][j] - v), (E[1][j], v - E[1][j])):
            if abs(e) < INF and d > best[0]: best = (d, j, e)
    return best
def holds(m, x, E): return all((abs(e) == INF or d <= 1e-6 + (0 if m.integer[j] else 2.2e-12 * abs(e))) for j, v in enumerate(x) for e, d in ((E[0][j], E[0][j] - v), (E[1][j], v - E[1][j])))
a = b = 0; changed = []
for s in range(1, 1001):
    m = M["plantedmixed-%d" % s]; n2 = []; n6 = []; old, new = ends2.ends(m, note=n2), ends6.ends(m, note=n6); x = P[s]; ho, hn = holds(m, x, old), holds(m, x, new); a += ho; b += hn
    if ho != hn: changed.append((s, ho, hn, dist(m, x, old), dist(m, x, new), n2[0], n6[0], old, new))
print("within with the stop %d, without it %d; changed %d" % (a, b, len(changed)))
for s, ho, hn, d0, d1, k2, k6, old, new in changed:
    m = M["plantedmixed-%d" % s]; cr = [(j, new[0][j] - new[1][j]) for j in range(m.n) if new[0][j] > new[1][j]]; j = d1[1]
    ent = [(i, abs(v), max(abs(w) for _, w in es)) for i, (_, _, es) in enumerate(m.rows) for k, v in es if k == j]
    print("%4d %s -> %s: %.3g -> %.3g beyond an end of %s x%d; run then: %s, now: sweeps %.2f stop %s; crossed: %s" % (s, "within" if ho else "beyond", "within" if hn else "beyond", d0[0], d1[0], "whole" if m.integer[j] else "continuous", j, k2[0], k6[0], k6[1], ", ".join("x%d by %.2g" % c for c in cr)))
