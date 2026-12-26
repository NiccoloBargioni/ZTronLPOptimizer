# Exact arithmetic on the probe's lines: how far above the planted point, and what the excess is made of.
import ast, sys
from fractions import Fraction as F
lines = [l.rstrip("\n").split("|") for l in open(sys.argv[1])]
planted = {int(f[2]): float(f[3]) for f in lines if f[1] == "PLANTED"}
print("planted points:", len(planted), "largest miss of a row by a planted point:", max(float(f[4]) for f in lines if f[1] == "PLANTED"))
for method in ("dual", "primal"):
    for way in ("default", "insideRange", "none"):
        ex = sorted((float(f[7]), int(f[4]), float(f[8])) for f in lines if f[1] == "ABOVE" and f[2] == method and f[3] == way)
        if not ex: print(method, way, "none above"); continue
        print(f"{method:6s} {way:11s}: {len(ex)} above; relative excess smallest {ex[0][0]:.3g}, median {ex[len(ex)//2][0]:.3g}, largest {ex[-1][0]:.3g} (seed {ex[-1][1]}); "
              f"above by more than 1e-5: {sum(1 for e in ex if e[0] > 1e-5)}, by more than 1e-3: {sum(1 for e in ex if e[0] > 1e-3)}, by more than 0.1: {sum(1 for e in ex if e[0] > 0.1)}; "
              f"largest miss of a row among them {max(e[2] for e in ex):.3g}")
        if way != "insideRange": print("        ", [(e[1], float(f"{e[0]:.3g}")) for e in ex])
def fr(v): return [F(x) for x in v]
for f in lines:
    if f[1] != "DUMP": continue
    method, seed = f[2], int(f[3])
    d = ast.literal_eval(f[4].replace("inf", "1e999"))
    cols = [fr(c) for c in d["columns"]]; n = len(cols); m = len(d["b"])
    c, b, xp, x, y, dd = fr(d["c"]), fr(d["b"]), fr(d["point"]), fr(d["x"]), fr(d["y"]), d["d"]
    row = lambda v, i: sum(cols[j][i] * v[j] for j in range(n))
    rhat = [row(x, i) - b[i] for i in range(m)]; rho = [row(xp, i) - b[i] for i in range(m)]
    excess = sum(c[j] * (x[j] - xp[j]) for j in range(n))
    # the sign convention of the duals: d = c - A'y or c + A'y, whichever is nearer the answer's reduced costs
    best = None
    for s in (1, -1):
        dj = [c[j] - s * sum(cols[j][i] * y[i] for i in range(m)) for j in range(n)]
        err = max(abs(float(dj[j]) - dd[j]) for j in range(n))
        if best is None or err < best[0]: best = (err, s, dj)
    err, s, dj = best
    yterm = s * sum(y[i] * (rhat[i] - rho[i]) for i in range(m))
    dterm = sum(dj[j] * (x[j] - xp[j]) for j in range(n))
    assert excess == yterm + dterm
    pos = [(float(dj[j] * (x[j] - xp[j])), j, float(dj[j]), float(x[j] - xp[j]), "lower" if d["x"][j] == d["xl"][j] else "upper" if d["x"][j] == d["xu"][j] else "between") for j in range(n) if dj[j] * (x[j] - xp[j]) > 0]
    neg = sum(float(dj[j] * (x[j] - xp[j])) for j in range(n) if dj[j] * (x[j] - xp[j]) < 0)
    print(f"seed {seed} {method}: m {m} n {n}; excess {float(excess):.6g} = duals times the rows' misses {float(yterm):.6g} + reduced costs times the distance {float(dterm):.6g} (exact identity holds)")
    print(f"    largest |y| {max(abs(float(v)) for v in y):.4g}; exact misses of the rows at the answer {[float(f'{float(v):.3g}') for v in rhat]}, at the planted point {[float(f'{float(v):.3g}') for v in rho]}")
    print(f"    reduced costs (exact, convention {'c - Ay' if s == 1 else 'c + Ay'}, off the answer's by {err:.3g}): terms above zero {[(float(f'{p[0]:.4g}'), 'x%d' % p[1], float(f'{p[2]:.4g}'), float(f'{p[3]:.4g}'), p[4]) for p in sorted(pos, reverse=True)]}; terms below zero sum {neg:.6g}")
    print(f"    objective {float(sum(c[j]*x[j] for j in range(n))):.10g}; largest |x| {max(abs(v) for v in d['x']):.4g}; largest |d| {max(abs(v) for v in dd):.4g}")
