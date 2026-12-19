"""Exact arithmetic before group PRE-16 is built (rule P8, the merge of a proportional pair
of duplicate columns and its postsolve). Rationals throughout; doubles only where a part says
so, and then every double is read as the rational it is.

j the kept column, k the removed one, a_k = lam*a_j, z = x_j + lam*x_k.
usage: python3 -I exact-merged-columns.py
"""
from fractions import Fraction as F
import math, random, struct

INF = math.inf
rnd = random.Random(20261214)

def merged(lj, uj, lk, uk, lam):
    """The row's merged bounds: [lj + lam*lk, uj + lam*uk] for lam > 0, x_k's ends swapped for lam < 0."""
    a, b = (lk, uk) if lam > 0 else (uk, lk)
    lo = -INF if (lj == -INF or abs(a) == INF) else lj + lam * a
    hi = INF if (uj == INF or abs(b) == INF) else uj + lam * b
    return lo, hi

def nearest_zero(l, u):
    """The finite bound nearest zero, 0 when the column has none; of two equally near, the lower."""
    if l == -INF and u == INF: return F(0)
    if l == -INF: return u
    if u == INF: return l
    return l if abs(l) <= abs(u) else u

def split(z, lj, uj, lk, uk, lam):
    """Row PRE-16.3 as written. Returns (x_j, x_k, branch)."""
    xk = nearest_zero(lk, uk)
    xj = z - lam * xk
    if xj < lj: return lj, (z - lj) / lam, "j at lower"
    if xj > uj: return uj, (z - uj) / lam, "j at upper"
    return xj, xk, "k at its bound"

def rat(lo=-50, hi=50, den=8):
    return F(rnd.randint(lo * den, hi * den), den)

def box():
    kind = rnd.randrange(6)
    a, b = sorted((rat(), rat()))
    if kind == 0: return -INF, INF
    if kind == 1: return a, INF
    if kind == 2: return -INF, b
    if kind == 3: return a, a
    return a, b

def inside(x, l, u): return l <= x <= u

print("== Part 1. The merged bounds are the range of z over the box, and the split of row PRE-16.3 stays in both boxes ==")
cases = bad_range = bad_split = bad_sum = 0
branches = {}
ends = 0
for _ in range(200000):
    lj, uj = box(); lk, uk = box()
    lam = rat(-6, 6)
    if lam == 0: continue
    lo, hi = merged(lj, uj, lk, uk, lam)
    cases += 1
    # a point of the box maps into the merged range
    def pick(l, u):
        if l == -INF and u == INF: return rat(-200, 200)
        if l == -INF: return u - abs(rat(0, 200))
        if u == INF: return l + abs(rat(0, 200))
        return l + (u - l) * F(rnd.randint(0, 16), 16)
    xj, xk = pick(lj, uj), pick(lk, uk)
    z = xj + lam * xk
    if not inside(z, lo, hi): bad_range += 1
    # every z of the merged range (ends included) splits into the two boxes
    zs = [z]
    if lo != -INF: zs.append(lo); ends += 1
    if hi != INF: zs.append(hi); ends += 1
    if lo != -INF and hi != INF: zs.append(lo + (hi - lo) * F(rnd.randint(0, 64), 64))
    for zz in zs:
        sj, sk, branch = split(zz, lj, uj, lk, uk, lam)
        branches[branch] = branches.get(branch, 0) + 1
        if not (inside(sj, lj, uj) and inside(sk, lk, uk)): bad_split += 1
        if sj + lam * sk != zz: bad_sum += 1
print(f"{cases} pairs of boxes with a ratio of either sign; {bad_range} points of the box outside the merged range;")
print(f"{sum(branches.values())} values of z split ({ends} of them an end of the range): {bad_split} outside a box, {bad_sum} with x_j + lam*x_k != z; branches {branches}")

print("\n== Part 2. At an end of the merged range the split is the pair of bounds that compose it ==")
n = wrong = 0
for _ in range(100000):
    lj, uj = box(); lk, uk = box(); lam = rat(-6, 6)
    if lam == 0: continue
    lo, hi = merged(lj, uj, lk, uk, lam)
    if lo != -INF:
        n += 1
        sj, sk, _ = split(lo, lj, uj, lk, uk, lam)
        if (sj, sk) != (lj, lk if lam > 0 else uk): wrong += 1
    if hi != INF:
        n += 1
        sj, sk, _ = split(hi, lj, uj, lk, uk, lam)
        if (sj, sk) != (uj, uk if lam > 0 else lk): wrong += 1
print(f"{n} ends: {wrong} where the split is not (bound of j, the bound of k that composes the end)")

print("\n== Part 3. Rows, objective and reduced costs for an exact multiple with exactly proportional costs ==")
n = bad = 0
for _ in range(50000):
    m = rnd.randint(1, 4)
    aj = [rat(-9, 9) for _ in range(m)]; lam = rat(-6, 6)
    if lam == 0: continue
    ak = [lam * v for v in aj]; cj = rat(); ck = lam * cj
    xj, xk = rat(), rat(); y = [rat() for _ in range(m)]
    z = xj + lam * xk
    n += 1
    rows_ok = all(aj[i] * xj + ak[i] * xk == aj[i] * z for i in range(m))
    obj_ok = cj * xj + ck * xk == cj * z
    dj = cj - sum(aj[i] * y[i] for i in range(m)); dk = ck - sum(ak[i] * y[i] for i in range(m))
    if not (rows_ok and obj_ok and dk == lam * dj): bad += 1
print(f"{n} cases: {bad} where a row, the objective or d_k = lam*d_j fails")

print("\n== Part 4. Costs proportional only to 1e-10 (the band of PRE-15.3): what the merge does ==")
def dbl(x): return F(x)
cj = 1e4; lam = 1.0; ck = 1e4 * (1 - 9e-11)
p = lam * cj
band = abs(ck - p) <= 1e-10 * max(abs(ck), abs(p))
delta = dbl(ck) - dbl(lam) * dbl(cj)
print(f"c_j = {cj!r}, c_k = {ck!r}, lam = 1: |c_k - fl(lam*c_j)| = {abs(ck - p)!r}, inside the band: {band}; exact c_k - lam*c_j = {float(delta)!r}")
# min c_j x_j + c_k x_k, x_j + x_k >= 1, both in [0, 10]. Vertices of the true problem:
verts = [(F(1), F(0)), (F(0), F(1)), (F(10), F(0)), (F(0), F(10)), (F(10), F(10))]
best = min(verts, key=lambda v: dbl(cj) * v[0] + dbl(ck) * v[1])
true_obj = dbl(cj) * best[0] + dbl(ck) * best[1]
# merged: z in [0, 20], cost c_j, z >= 1: z = 1, y = c_j; split: x_k = 0, x_j = 1
sj, sk, _ = split(F(1), F(0), F(10), F(0), F(10), F(1))
merged_obj = dbl(cj) * sj + dbl(ck) * sk
dk = dbl(ck) - dbl(cj)  # y = c_j, a_k = 1
print(f"true optimum at (x_j, x_k) = {tuple(map(float, best))}, objective {float(true_obj)!r}; through the merge (x_j, x_k) = {(float(sj), float(sk))}, objective {float(merged_obj)!r}")
print(f"  objective off by {float(merged_obj - true_obj)!r} ({float((merged_obj - true_obj) / true_obj)!r} of it); reduced cost of x_k at its lower bound {float(dk)!r} against a dual tolerance of 1e-7")
print("  the same pair with x_j <= 10 without a lower bound and x_k >= 0 without an upper bound: the direction (-1, +1) keeps the row")
print(f"  and changes the objective by {float(delta)!r} per unit: the problem as given is unbounded; the merged z is free with cost c_j and z >= 1: optimal at z = 1")
print("how often, for costs of each size (lam in {2, 0.5, 3, -7, 1}, c_k inside the band but not the rounded product):")
for size in (1e0, 1e2, 1e3, 1e4, 1e6, 1e8):
    over = tot = 0
    for _ in range(20000):
        lamv = rnd.choice([2.0, 0.5, 3.0, -7.0, 1.0])
        cjv = size * rnd.uniform(0.5, 2) * rnd.choice([-1, 1]); pv = lamv * cjv
        ckv = pv * (1 + rnd.uniform(-9.9e-11, 9.9e-11))
        if not abs(ckv - pv) <= 1e-10 * max(abs(ckv), abs(pv)): continue
        tot += 1
        d = abs(dbl(ckv) - dbl(lamv) * dbl(cjv))
        if d > F(1e-7) * min(1, abs(dbl(lamv))): over += 1
    print(f"  |c_j| near {size:g}: {over} of {tot} pairs inside the band have |c_k - lam*c_j| above 1e-7*min(1, |lam|)")
print("and the rounded product c_k = fl(lam*c_j) (the planted copies): |c_k - lam*c_j| in units of 2^-53*|lam*c_j|:")
worst = F(0)
for _ in range(100000):
    lamv = rnd.choice([2.0, 0.5, 3.0, -7.0, 1.0, 0.1, 1 / 3]); cjv = rnd.uniform(-1e6, 1e6)
    if cjv == 0: continue
    pv = lamv * cjv
    d = abs(dbl(pv) - dbl(lamv) * dbl(cjv)) / (F(1, 2 ** 53) * abs(dbl(lamv) * dbl(cjv)))
    worst = max(worst, d)
print(f"  worst {float(worst)!r} (at most 1 by the rounding of one product)")

print("\n== Part 5. A pair that is a multiple only to 1e-10, merged ==")
aj = [1.0, 1.0]; ak = [1.0, 1 + 9e-11]
r = [dbl(ak[i]) - dbl(aj[i]) for i in range(2)]
print(f"columns (1, 1) and (1, 1 + 9e-11), lam = 1: residuals {[float(v) for v in r]}")
print("rows x_j + x_k = 0 and x_j + (1 + 9e-11)*x_k >= 5e-5, x_j free, x_k in [0, 1e6], costs equal:")
xk = F(5e-5) / r[1]
print(f"  the problem has the point x_k = {float(xk)!r}, x_j = {float(-xk)!r} (x_k <= 1e6: {xk <= 10**6}); merged, the rows say z = 0 and z >= 5e-5: infeasible by 5e-5")
print("  a row of the merged problem is off the problem's own by r_i*x_k: at most |r_i|*max(|xl_k|, |xu_k|)")
for M in (100.0, 1100.0, 1e6):
    print(f"    x_k in [0, {M:g}]: {float(abs(r[1]) * dbl(M))!r} against a removal tolerance of 1e-7")
print("  several merged into one kept column add up: three columns k with [0, 1100] each move the row by up to", float(3 * abs(r[1]) * 1100))

print("\n== Part 6. The split in doubles (x_k at its bound, x_j = z - lam*x_k; else x_k = (z - x_j)/lam) ==")
def fsplit(z, lj, uj, lk, uk, lam):
    if lk == -INF and uk == INF: xk = 0.0
    elif lk == -INF: xk = uk
    elif uk == INF: xk = lk
    else: xk = lk if abs(lk) <= abs(uk) else uk
    xj = z - lam * xk
    if xj < lj: return lj, (z - lj) / lam, 1
    if xj > uj: return uj, (z - uj) / lam, 2
    return xj, xk, 0
for scale in (1e0, 1e2, 1e4, 1e8):
    worst_sum = worst_out = 0.0; n = 0; outside = 0
    for _ in range(60000):
        def fbox():
            kind = rnd.randrange(5)
            a, b = sorted((rnd.uniform(-scale, scale), rnd.uniform(-scale, scale)))
            return [(-INF, INF), (a, INF), (-INF, b), (a, b), (a, b)][kind]
        lj, uj = fbox(); lk, uk = fbox(); lam = rnd.choice([2.0, 0.5, 3.0, -7.0, 1.0, -1.0, 0.1, -1 / 3])
        a, b = (lk, uk) if lam > 0 else (uk, lk)
        lo = lj + lam * a; hi = uj + lam * b
        if lo == -INF and hi == INF: z = rnd.uniform(-scale, scale)
        elif lo == -INF: z = hi - rnd.choice([0.0, rnd.uniform(0, scale)])
        elif hi == INF: z = lo + rnd.choice([0.0, rnd.uniform(0, scale)])
        else: z = rnd.choice([lo, hi, lo + (hi - lo) * rnd.random()]); z = min(max(z, lo), hi)
        xj, xk, _ = fsplit(z, lj, uj, lk, uk, lam)
        n += 1
        err = abs(dbl(xj) + dbl(lam) * dbl(xk) - dbl(z))
        worst_sum = max(worst_sum, float(err))
        out = max(lj - xj, xj - uj, lk - xk, xk - uk, 0.0)
        if out > 0: outside += 1
        worst_out = max(worst_out, out)
    print(f"  values up to {scale:g}: {n} splits; worst |x_j + lam*x_k - z| = {worst_sum:.3e}; {outside} with a value outside its box, worst by {worst_out:.3e}")

print("\n== Part 7. Statuses: z nonbasic and free (both merged ends infinite), z = 0 ==")
n = both = none_fits = 0
for _ in range(100000):
    lj, uj = box(); lk, uk = box(); lam = rat(-6, 6)
    if lam == 0: continue
    lo, hi = merged(lj, uj, lk, uk, lam)
    if lo != -INF or hi != INF: continue
    n += 1
    sj, sk, _ = split(F(0), lj, uj, lk, uk, lam)
    def nonbasic(x, l, u): return x == l or x == u or (l == -INF and u == INF and x == 0)
    if nonbasic(sj, lj, uj) and nonbasic(sk, lk, uk): both += 1
    else: none_fits += 1
print(f"{n} free merged columns at z = 0: {both} where both values of the split are a bound (or 0 on a free column), {none_fits} where one is neither")
lj, uj, lk, uk, lam = F(0), INF, F(0), INF, F(-1)
print("  the split of a free variable, x_j >= 0, x_k >= 0, lam = -1, z = 0:", tuple(map(float, split(F(0), lj, uj, lk, uk, lam)[:2])), "(both at their lower bounds)")
