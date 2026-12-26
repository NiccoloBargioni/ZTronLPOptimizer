"""measure.py: in fractions, on the doubles as stored: what a point misses, in the units that IncumbentRule.admits measures in, and
three measures of how far it is from the model as written.
  miss    the largest miss of a bound or side over what the rule allows without its part for rounding (1e-7, or 1e-7 of the row's unit)
  reach   for each row i and column j of it: how far x_j lies beyond the end that the row gives it with the others at their bounds
          as written, in x_j's own units (rule M1, one row); the largest
  chain   the same with the ends of each round used in the next (rule M1 run on, whole numbers fixed at the point's)"""
import sys
from fractions import Fraction as F
sys.path.insert(0, "/private/tmp/claude-501/s/149215044765/scratchpad/rep-tre01f/authors/scratch")
import tk
INF = tk.INF; D = F(1, 10**7); ROUND = F(22, 10**13)
def misses(m, x):
    """[(ratio to the plain allowance, name, absolute miss, allowance, rounding part, side)]"""
    X = [F(v) for v in x]; out = []
    for j in range(m.n):
        for side, s, name in ((m.l[j], 1, "x%d >= " % j), (m.u[j], -1, "x%d <= " % j)):
            if abs(side) == INF: continue
            miss = s * (F(side) - X[j])
            if miss > 0: out.append((miss / D, name + repr(side), miss, D, ROUND * abs(F(side)), side))
    for i, (lo, hi, es) in enumerate(m.rows):
        act = sum(F(a) * X[j] for j, a in es); size = sum(abs(F(a) * X[j]) for j, a in es); unit = min(F(1), max(abs(F(a)) for _, a in es))
        for side, s, name in ((lo, 1, "row %d >= " % i), (hi, -1, "row %d <= " % i)):
            if abs(side) == INF: continue
            miss = s * (F(side) - act)
            if miss > 0: out.append((miss / (D * unit), name + repr(side), miss, D * unit, ROUND * size, side))
    return sorted(out, reverse=True)
def ends(m, x, rounds, limit=200):
    """The largest distance of the point beyond an end, (distance, column, row, round), the integer columns fixed at the point's
    values where rounds > 1, and whether the ends cross (the part is empty as written, shown by the rows one at a time)."""
    X = [F(v) for v in x]; l = [None if v == -INF else F(v) for v in m.l]; u = [None if v == INF else F(v) for v in m.u]
    if rounds > 1:
        for j in range(m.n):
            if m.integer[j]: l[j] = u[j] = X[j]
    best = (F(0), None, None, 0); crossed = None
    for r in range(1, rounds + 1):
        nl, nu, moved = list(l), list(u), False
        for i, (lo, hi, es) in enumerate(m.rows):
            for j, a in es:
                a = F(a)
                for side, up in ((lo, False), (hi, True)):       # a x_j >= lo - sup(rest);  a x_j <= hi - inf(rest)
                    if abs(side) == INF: continue
                    rest = F(0)
                    for k, b in es:
                        if k == j: continue
                        b = F(b); v = (l[k] if (b > 0) == up else u[k])
                        if v is None: rest = None; break
                        rest += b * v
                    if rest is None: continue
                    e = (F(side) - rest) / a; upper = (a > 0) == up
                    d = X[j] - e if upper else e - X[j]
                    if d > best[0]: best = (d, j, i, r)
                    if upper and (nu[j] is None or e < nu[j]): nu[j] = e; moved = True
                    if not upper and (nl[j] is None or e > nl[j]): nl[j] = e; moved = True
        l, u = nl, nu
        for j in range(m.n):
            if l[j] is not None and u[j] is not None and l[j] > u[j] and crossed is None: crossed = (l[j] - u[j], j, r)
        if crossed or not moved: break
    return best, crossed
def text(m, x, note=""):
    ms = misses(m, x); one, _ = ends(m, x, 1); ch, cr = ends(m, x, 60)
    print("%s %s value %.12g" % (m.name, note, float(m.objective(x))))
    for r, name, miss, allow, rnd, side in ms[:6]: print("    misses %-32s by %.4g = %.4f of the plain part (%.3g), rounding part %.3g" % (name, float(miss), float(r), float(allow), float(rnd)))
    print("    reach (one row): %.4g at x%s by row %s;  chain: %.4g at x%s by row %s in round %d;  ends cross: %s" % (float(one[0]), one[1], one[2], float(ch[0]), ch[1], ch[2], ch[3], "no" if cr is None else "by %.4g at x%d in round %d" % (float(cr[0]), cr[1], cr[2])))
    return float(ms[0][0]) if ms else 0.0, float(one[0]), float(ch[0]), cr
