"""Exact arithmetic for the rule on bounds that cross (2026-12-14), before any proof or code.

The rule as it is (v0.1): lower > upper is read as one value, the midpoint, when
    lower - upper <= tau * (1 + |lower|)          ("relative")
The rule HiGHS applies (source read and HiGHS 1.16.1 run on the same models):
    lower - upper <= tau                            ("absolute"), tau = 1e-7 by default.
Run: python3 -I exact-crossed-bounds.py
"""
from fractions import Fraction as F
import random, struct, math

tau = F(1, 10**7)
def relative(l, u): return l - u <= tau * (1 + abs(l))
def absolute(l, u): return l - u <= tau
print("Part 1. The cases measured on HiGHS 1.16.1 (lower, upper; old rule, new rule; HiGHS)")
cases = [("1e8 + 1 against 1e8", F(10**8 + 1), F(10**8), "infeasible"),
         ("1e6 + 0.01 against 1e6", F(1000000.01), F(10**6), "infeasible"),
         ("1 + 5e-8 against 1", F(1.0 + 5e-8), F(1), "optimal"),
         ("1 + 2e-7 against 1", F(1.0 + 2e-7), F(1), "infeasible"),
         ("1e8 + 4.47e-8 against 1e8", F(1e8 + 4.470348358154297e-08), F(10**8), "optimal"),
         ("1e8 + 2.09e-7 against 1e8", F(1e8 + 2.086162567138672e-07), F(10**8), "infeasible"),
         ("1e12 + one ulp against 1e12", F(1e12 + 0.0001220703125), F(10**12), "infeasible"),
         ("1 + one ulp against 1", F(1.0000000000000002), F(1), "optimal")]
agree = 0
for name, l, u, highs in cases:
    old = "one value" if relative(l, u) else "infeasible"
    new = "one value" if absolute(l, u) else "infeasible"
    same = (new == "one value") == (highs == "optimal")
    agree += same
    print(f"  {name:32} gap {float(l - u):.3e}: old {old:10} new {new:10} HiGHS {highs:10} {'agrees' if same else 'DIFFERS'}")
print(f"  the new rule agrees with HiGHS on {agree} of {len(cases)}")

print("Part 2. Every crossing the new rule reads as one value, the old rule read so too (10^5 random rationals)")
rng = random.Random(20261214); bad = 0; moved = 0
for _ in range(100000):
    u = F(rng.randint(-10**12, 10**12), rng.randint(1, 10**4))
    l = u + F(rng.randint(1, 10**9), 10**rng.randint(6, 15))
    if absolute(l, u) and not relative(l, u): bad += 1
    if relative(l, u) and not absolute(l, u): moved += 1
print(f"  read as one value by the new rule and not by the old: {bad}; moved from one value to infeasible: {moved}")

print("Part 3. The midpoint misses each bound by half the crossing: at most tau/2 under the new rule, unbounded under the old")
worst_new = F(0); worst_old = F(0)
for _ in range(100000):
    u = F(rng.randint(-10**12, 10**12), rng.randint(1, 10**4))
    l = u + F(rng.randint(1, 10**9), 10**rng.randint(6, 15))
    m = (l + u) / 2
    assert l - m == (l - u) / 2 == m - u
    if absolute(l, u): worst_new = max(worst_new, l - m)
    if relative(l, u): worst_old = max(worst_old, l - m)
print(f"  worst miss of a bound: new rule {float(worst_new):.3e} (tau/2 = {float(tau/2):.1e}); old rule {float(worst_old):.3e}")
assert worst_new <= tau / 2

print("Part 4. Two singleton rows a*z = b1 and a'*z = b2: at the midpoint each row is missed by |coefficient| * gap / 2")
for a, b1, ap, b2 in [(1, F(10**8), 1, F(10**8) + 1), (10**6, F(10**6), 10**6, F(1000000.05)), (3, F(3), 7, F(7) + F(7, 10**8))]:
    l, u = max(b1 / a, b2 / ap), min(b1 / a, b2 / ap)
    m = (l + u) / 2
    print(f"  {a}*z = {float(b1)!r}, {ap}*z = {float(b2)!r}: gap {float(l - u):.3e}, old {'one value' if relative(l, u) else 'infeasible'}, new {'one value' if absolute(l, u) else 'infeasible'}; rows missed by {float(abs(a * m - b1)):.3e} and {float(abs(ap * m - b2)):.3e}")
    assert abs(a * m - b1) == abs(a) * (l - u) / 2 and abs(ap * m - b2) == abs(ap) * (l - u) / 2

print("Part 5. In doubles: is fl(lower - upper) the exact difference, and is the comparison with tau the exact one?")
def dbl(x): return struct.unpack('<d', struct.pack('<d', x))[0]
inexact = 0; wrong = 0; n = 0
for _ in range(200000):
    u = rng.uniform(-1, 1) * 10.0 ** rng.randint(-3, 13)
    k = rng.randint(1, 4096)
    l = u
    for _ in range(k): l = math.nextafter(l, math.inf)
    if rng.random() < 0.3: l = u + rng.uniform(0, 4e-7)
    if not l > u: continue
    n += 1
    gap = l - u
    if F(gap) != F(l) - F(u): inexact += 1
    if (gap <= 1e-7) != (F(l) - F(u) <= F(1e-7)): wrong += 1
print(f"  {n} pairs: difference not exact in {inexact}; comparison with the double 1e-7 differs from the exact one in {wrong}")
print("Part 6. Where one rounding unit is already above tau: the first power of two")
p = 0
while math.ulp(2.0 ** p) <= 1e-7: p += 1
print(f"  ulp(x) > 1e-7 from |x| >= 2^{p} = {2.0 ** p:.4g}: there two doubles that differ at all differ by more than tau")
