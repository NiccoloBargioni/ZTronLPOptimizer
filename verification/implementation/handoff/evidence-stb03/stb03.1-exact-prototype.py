# Exact-arithmetic prototype of the dual bound of SPECIFICATION-v0.2 §4.4 (STB-03.1, 2026-12-06).
#
# The bound of a problem's own numbers, summed over the rationals, against three ways of summing
# it in doubles: plain sums; Neumaier sums of rounded products (row STB-03.1 as it was worded);
# Neumaier sums that also carry what each product rounds away (as built).
#
# The problems are shaped like an optimal basis: about half of the columns have a reduced cost
# that is zero but for rounding (c_j is the double nearest to (Aᵀy)_j) and bounds of the size
# named in the first column; the others have a reduced cost of 0.2 to 3 and bounds of size 1.
# Nothing makes the multipliers optimal: the bound is computed at the y the costs were built
# from. The exact bound is then of size 10 to 100 (median 33 to 37, at most 104, for bounds up
# to 1e15; median 2,600 and at most 20,000 at 1e18, where the rounding of c_j itself, times
# the bound, is part of the exact bound: stb03.1-differential.txt), and what a rounded reduced
# cost does on a large bound is seen against it. "above in, by at most": in how many of the
# 200 problems the double is above the exact bound, and the largest such excess.
#
# Run: python3 -I verification/implementation/handoff/evidence-stb03/stb03.1-exact-prototype.py
# Output of 2026-12-06: stb03.1-exact-prototype.txt beside this file.
import random, sys
from fractions import Fraction as F

def neumaier_add(state, x):
    s, lost = state
    t = s + x
    lost += (s - t) + x if abs(s) >= abs(x) else (x - t) + s
    return (t, lost)

def prod_err(a, b):
    p = a * b
    return p, float(F(a) * F(b) - F(p))   # exact: the error of a product is a double (no underflow here)

def bound_exact(P, y):
    c, c0, cols, xl, xu, rl, ru = P
    total = F(c0)
    for i, yi in enumerate(y):
        if yi > 0: total += F(yi) * F(rl[i])
        elif yi < 0: total += F(yi) * F(ru[i])
    for j, col in enumerate(cols):
        d = F(c[j]) - sum(F(a) * F(y[i]) for i, a in col)
        if d > 0: total += d * F(xl[j])
        elif d < 0: total += d * F(xu[j])
    return total

def bound_float(P, y, mode):
    c, c0, cols, xl, xu, rl, ru = P
    def new(): return (0.0, 0.0)
    def add(st, x): return neumaier_add(st, x) if mode != "plain" else (st[0] + x, 0.0)
    def addp(st, a, b):
        if mode == "exact-products":
            p, e = prod_err(a, b)
            st = (st[0], st[1] + e)
            return add(st, p)
        return add(st, a * b)
    total = add(new(), c0)
    for i, yi in enumerate(y):
        if yi > 0: total = addp(total, yi, rl[i])
        elif yi < 0: total = addp(total, yi, ru[i])
    for j, col in enumerate(cols):
        d = add(new(), c[j])
        for i, a in col: d = addp(d, -a, y[i])
        dj = d[0] + d[1]
        if dj > 0: bnd = xl[j]
        elif dj < 0: bnd = xu[j]
        else: continue
        if mode == "exact-products":
            total = addp(total, d[0], bnd); total = addp(total, d[1], bnd)
        else:
            total = addp(total, dj, bnd)
    return total[0] + total[1]

def problem(rng, m, n, big):
    cols, c, xl, xu = [], [], [], []
    ystar = [rng.choice([-1, 1]) * rng.uniform(0.2, 3) for _ in range(m)]
    for j in range(n):
        rows = [i for i in range(m) if rng.random() < 0.4] or [rng.randrange(m)]
        col = [(i, rng.choice([-1, 1]) * rng.uniform(0.5, 4)) for i in rows]
        cols.append(col)
        aty = float(sum(F(a) * F(ystar[i]) for i, a in col))     # the double nearest to (Aᵀy)_j
        if rng.random() < 0.5:
            c.append(aty); lo = -rng.uniform(1, 4) * big; xl.append(lo); xu.append(lo + rng.uniform(2, 8) * big)
        else:
            c.append(aty + rng.choice([-1, 1]) * rng.uniform(0.2, 3)); lo = -rng.uniform(0, 4); xl.append(lo); xu.append(lo + rng.uniform(1, 8))
    rl = [-rng.uniform(0, 5) for _ in range(m)]
    ru = [l + rng.uniform(0, 5) for l in rl]
    return (c, rng.uniform(-3, 3), cols, xl, xu, rl, ru), ystar

rng = random.Random(20261206)
print("bound of the large columns | bounds | plain: above in, by at most | Neumaier, rounded products | Neumaier, exact products")
for big in [1.0, 1e3, 1e6, 1e9, 1e12, 1e15, 1e18]:
    worst = {k: F(0) for k in ("plain", "neumaier", "exact-products")}
    above = {k: 0 for k in worst}
    runs = 0
    for _ in range(200):
        P, ystar = problem(rng, rng.randint(3, 12), rng.randint(3, 20), big)
        exact = bound_exact(P, ystar)
        runs += 1
        for mode in worst:
            over = F(bound_float(P, ystar, mode)) - exact
            if over > 0: above[mode] += 1
            worst[mode] = max(worst[mode], over)
    print(f"{big:8g} | {runs} | " + " | ".join(f"{above[k]:3d}, {float(worst[k]):.3g}" for k in worst))
