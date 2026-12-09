# Reviewer: a line-by-line port of step/DualBound.swift to Python doubles, with an exact fma,
# the deterministic tests of DualBoundTests.swift, and candidate mutants.
import math
from fractions import Fraction as F
INF = math.inf

def fma(a, b, c):
    if not (math.isfinite(a) and math.isfinite(b) and math.isfinite(c)):
        return a * b + c
    try:
        return float(F(a) * F(b) + F(c))
    except OverflowError:
        return INF if F(a) * F(b) + F(c) > 0 else -INF

class NS:
    def __init__(s, mut): s.sum = 0.0; s.lost = 0.0; s.mut = mut
    def add(s, x):
        total = s.sum + x
        if "kahan" in s.mut:
            s.lost += (s.sum - total) + x
        else:
            s.lost += ((s.sum - total) + x) if abs(s.sum) >= abs(x) else ((x - total) + s.sum)
        s.sum = total
    def addp(s, a, b):
        p = a * b
        if "flip_err" in s.mut: s.lost += fma(a, b, -p) * -1
        else: s.lost += fma(a, b, -p)
        s.add(p)
    def value(s): return s.sum + s.lost

class LP:
    def __init__(s, c, xl, xu, rows=(), rl=(), ru=(), c0=0.0, cols=None):
        s.c, s.c0, s.xl, s.xu, s.rl, s.ru = list(c), c0, list(xl), list(xu), list(rl), list(ru)
        s.m, s.n = len(s.rl), len(s.c)
        if cols is None:
            cols = [[(i, rows[i][j]) for i in range(s.m) if rows[i][j] != 0] for j in range(s.n)]
        s.cols = cols

def dual_bound(lp, y, mut=()):
    if len(y) != lp.m: return None
    total = NS(mut); total.add(lp.c0)
    for i in range(lp.m):
        mlt = y[i]
        if mlt == 0: continue
        b = lp.rl[i] if mlt > 0 else lp.ru[i]
        if not math.isfinite(b): return None
        total.addp(mlt, b)
    for j in range(lp.n):
        d = NS(mut); d.add(lp.c[j])
        for i, a in lp.cols[j]:
            d.addp(-a, y[i])
        rc = d.value()
        if "zero_parts" in mut:
            if d.sum == 0 and d.lost == 0: continue
        elif rc == 0: continue
        b = lp.xl[j] if rc > 0 else lp.xu[j]
        if not math.isfinite(b): return None
        total.addp(d.sum, b)
        if "lost_rounded" in mut: total.add(d.lost * b)
        else: total.addp(d.lost, b)
    v = total.value()
    return v if math.isfinite(v) else None

def exact_formula(lp, y):
    t = F(lp.c0)
    for i in range(lp.m):
        if y[i] > 0:
            if not math.isfinite(lp.rl[i]): return None
            t += F(y[i]) * F(lp.rl[i])
        elif y[i] < 0:
            if not math.isfinite(lp.ru[i]): return None
            t += F(y[i]) * F(lp.ru[i])
    for j in range(lp.n):
        d = F(lp.c[j]) - sum((F(a) * F(y[i]) for i, a in lp.cols[j]), F(0))
        if d > 0:
            if not math.isfinite(lp.xl[j]): return None
            t += d * F(lp.xl[j])
        elif d < 0:
            if not math.isfinite(lp.xu[j]): return None
            t += d * F(lp.xu[j])
    return t

tenth = 0.1; three = float.fromhex("0x1.3333333333334p-2"); T = 2.0**60
def small(c0=0.0): return LP([1, 1], [0, 0], [3, 3], [[1, 1]], [1], [INF], c0)
CASES = [
 ("small y1", small(), [1], 1), ("small y0", small(), [0], 0), ("small y2", small(), [2], -4),
 ("small c0 5", small(5), [1], 6), ("small -2.5", small(-2.5), [0], -2.5), ("small -1", small(), [-1], None),
 ("e9a", LP([1, 1, 1], [1e16, 1, -1e16], [2e16, 2, 0]), [], 1),
 ("e9b", LP([0], [0], [7], [[1], [1], [1]], [0, 0, 0], [0, 0, 0]), [1e16, 1, -1e16], -7),
 ("e4", LP([three, 3], [-T, -T], [T, T], [[tenth, 1]], [0], [0]), [3], -32),
 ("e6", LP([tenth, 1], [3, -three], [4, 0]), [], -2.0**-55),
 ("e7", LP([tenth], [0], [10], [[1]], [3], [4], -three), [tenth], -2.0**-55),
 ("e5", LP([1, 1], [T, -T], [2 * T, 0], [[1, 0]], [T], [INF]), [2.0**-60], 0),
 ("e8", LP([1, 1], [1e16, -1], [2e16, 0]), [], 1e16),
 ("paid", LP([6], [-INF], [INF], [[2]], [4], [INF]), [3], 12),
]
# Reviewer cases
X = 2.0**62
unsound = LP([2.0**53, -2.0**115], [-INF, 1], [INF, 1],
             cols=[[(0, -1.0), (1, 2.0**-60), (2, 1.0), (3, 1.0)], []],
             rl=[-X, 4.0, X, X], ru=[INF] * 4)
cancel = LP([1e16], [-INF], [INF], [[1], [1], [1]], [0, 0, 0], [0, 0, 0])
REVIEW = [("free column, parts cancel", cancel, [-1, -1, 1e16 + 2]),
          ("unsound", unsound, [1, 1, 1, 2.0**53])]

if __name__ == "__main__":
    for mut in [(), ("kahan",), ("flip_err",), ("zero_parts",), ("lost_rounded",)]:
        bad = [name for name, lp, y, want in CASES if dual_bound(lp, y, mut) != want]
        print("mutant", mut or "none", "fails on:", bad)
    for name, lp, y in REVIEW:
        print(name, "->", dual_bound(lp, y), "exact formula:", exact_formula(lp, y),
              "| zero_parts mutant:", dual_bound(lp, y, ("zero_parts",)))
    # the unsound case: the only feasible point and its objective, exactly
    x0, x1 = F(X), F(1)
    act = [sum(F(a) * x0 for i2, a in unsound.cols[0] if i2 == i) for i in range(4)]
    print("activities", [float(v) for v in act], "rl", unsound.rl, "objective", F(2**53) * x0 + F(-2**115) * x1)
