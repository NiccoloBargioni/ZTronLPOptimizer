# Exact arithmetic for the repair of row PRE-21.2 (2026-12-20): which snap cuts off an integer point
# that the row allows exactly, and which keeps a point that is feasible only within the tolerance.
# Row: a*x + y <= ru, y >= yl, x integer. The code: q = fl(fl(ru - yl) / a), bound = floor(fl(q + snap(q))).
import math, random
from fractions import Fraction as F
TAU, INTEGRALITY = 1e-7, 1e-6
def cut_exact(lo, hi, trials, snap, seed=21):
    rnd = random.Random(seed); cut = 0; first = None
    for _ in range(trials):
        K = rnd.randrange(lo, hi); a = rnd.uniform(0.05, 20.0)
        yl = rnd.uniform(0.0, 1.0) * rnd.choice([1e-9, 1e-3, 1.0, 1e3])
        target = F(a) * K + F(yl); ru = float(target)
        while F(ru) < target: ru = math.nextafter(ru, math.inf)
        q = (ru - yl) / a
        if math.floor(q + snap(q)) < K:
            cut += 1; first = first or (K, a, q)
    return cut, first
def cut_within_tolerance(lo, hi, trials, snap, coefficient, seed=22):
    # x = K misses the row by t in (0, TAU] in the row's units: ru = a*K + yl - t. Is K kept?
    rnd = random.Random(seed); cut = 0
    for _ in range(trials):
        K = rnd.randrange(lo, hi); a = coefficient(rnd)
        yl = rnd.uniform(0.0, 1.0); t = rnd.uniform(0.05, 1.0) * TAU
        ru = float(F(a) * K + F(yl) - F(t))
        if F(a) * K + F(yl) - F(ru) > F(TAU): continue      # rounding of ru pushed it past the tolerance
        q = (ru - yl) / a
        if math.floor(q + snap(q)) < K: cut += 1
    return cut
snaps = (("row as written: 1e-9", lambda q: 1e-9),
         ("HiGHS: the tolerance, 1e-7", lambda q: TAU),
         ("item 42 (a) as offered: max(tolerance, integerSnap)", lambda q: max(TAU, min(1e-9 * max(1.0, abs(q)), INTEGRALITY))),
         ("the repair as built: max(tolerance, integerSnap, 2 ulp)", lambda q: max(TAU, min(1e-9 * max(1.0, abs(q)), INTEGRALITY), 2 * math.ulp(q))))
ranges = ((1, 1000), (10**4, 10**5), (10**6, 4*10**6), (10**7, 10**8), (10**8, 10**9), (10**9, 10**10), (10**10, 10**11), (10**11, 10**12))
for name, snap in snaps:
    print(name)
    for lo, hi in ranges:
        cut, first = cut_exact(lo, hi, 20000, snap)
        print(f"  exact point, K in [{lo:.0e}, {hi:.0e}): cut off on {cut} of 20000", first or "")
    for label, coef in (("a = 1", lambda r: 1.0), ("a in [1, 20]", lambda r: r.uniform(1, 20)), ("a in [0.05, 1]", lambda r: r.uniform(0.05, 1)), ("a in [1e-3, 0.05]", lambda r: r.uniform(1e-3, 0.05))):
        print(f"  point within the tolerance of the row, K in [1, 1000), {label}: cut off on {cut_within_tolerance(1, 1000, 20000, snap, coef)} of 20000")
