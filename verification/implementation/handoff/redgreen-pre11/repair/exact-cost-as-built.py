"""Exact arithmetic for the threshold as the repair builds it (all three branches), before
the proof of the subnormal branch. Mirrors freeSingletonCostRounding:
  exactQuotient (cj == 0)        -> the rule writes the cost as computed, no threshold
  |q| < smallest normal          -> T = 2^-1074 * (|w| / 2)            (absolute rounding of q)
  else                           -> T = |(q*u)*w| or |q*(w*u)|, the larger factor scaled first
Claims, on doubles with exact rationals:
  Z   exact cost 0                      =>  |cost| <= T
  S   cost >  T => exact > 0 ;  cost < -T => exact < 0     (a kept cost has the exact sign)
Cases where the computed cost or q is not finite are skipped (the rule declines them)."""
import random, math
from fractions import Fraction as Fr
def fl(x):
    try: return x.numerator / x.denominator
    except OverflowError: return math.inf if x > 0 else -math.inf
LEASTN = 2.2250738585072014e-308; TINY = 5e-324; U = 2.0 ** -53
def threshold(q, w):
    if abs(q) < LEASTN: return TINY * (abs(w) / 2)
    return abs((q * U) * w) if abs(q) >= abs(w) else abs(q * (w * U))
def isdouble(x):
    f = fl(x)
    return math.isfinite(f) and Fr(f) == x
stats = dict(cases=0, zeros=0, sub=0, ovf=0, badZ=0, badS=0, kept=0)
def one(cj, a, w, ck):
    if a == 0 or not all(map(math.isfinite, (cj, a, w, ck))): return
    try: q = cj / a
    except OverflowError: return
    if not math.isfinite(q) or cj == 0: return
    x = Fr(ck) - Fr(q) * Fr(w)
    cost = fl(x)
    if not math.isfinite(cost): return
    exact = Fr(ck) - Fr(cj) / Fr(a) * Fr(w)
    T = threshold(q, w)
    stats['cases'] += 1
    if abs(q) < LEASTN: stats['sub'] += 1
    if not math.isfinite(abs(q) * abs(w)) if abs(q) * abs(w) != math.inf else True:
        pass
    if abs(q) * abs(w) == math.inf: stats['ovf'] += 1
    if exact == 0:
        stats['zeros'] += 1
        if not abs(cost) <= T: stats['badZ'] += 1
    if abs(cost) > T:
        stats['kept'] += 1
        if (cost > 0) != (exact > 0) or exact == 0: stats['badS'] += 1
rng = random.Random(11)
for it in range(240000):
    kind = it % 6
    p = rng.randrange(1, 2**20) * rng.choice([-1, 1]); d = rng.randrange(1, 2**20) * rng.choice([-1, 1]); t = rng.randrange(1, 2**12) * rng.choice([-1, 1])
    if kind == 0:      # exact zeros, moderate exponents
        e1, e2, e3 = (rng.randrange(-30, 30) for _ in range(3))
    elif kind == 1:    # exact zeros, quotient subnormal or near the smallest normal
        e2 = rng.randrange(-20, 20); e1 = rng.randrange(-1074, -1010) + e2; e3 = rng.randrange(850, 1000)
        p = rng.randrange(1, 2**10) * rng.choice([-1, 1]); d = 2 ** rng.randrange(0, 6) * rng.choice([-1, 1])
    elif kind == 2:    # exact zeros, product near overflow
        e1 = rng.randrange(900, 990); e2 = rng.randrange(-20, 20); e3 = rng.randrange(-10, 60)
    if kind <= 2:
        cjx = Fr(p) * Fr(2) ** e1; ax = Fr(d) * Fr(2) ** e2; wx = Fr(d * t) * Fr(2) ** e3; ckx = Fr(p * t) * Fr(2) ** (e1 - e2 + e3)
        if not all(map(isdouble, (cjx, ax, wx, ckx))): continue
        one(fl(cjx), fl(ax), fl(wx), fl(ckx))
    elif kind == 3:    # random, moderate
        one(*(rng.uniform(-1, 1) * 10 ** rng.uniform(-6, 6) for _ in range(4)))
    elif kind == 4:    # near zero with a subnormal quotient: ck is the rounded product moved by a few ulps
        cj = math.ldexp(rng.randrange(1, 2**12) * rng.choice([-1, 1]), rng.randrange(-1074, -1040)); a = rng.uniform(1, 8) * rng.choice([-1, 1]); w = math.ldexp(rng.uniform(1, 2), rng.randrange(900, 1020)) * rng.choice([-1, 1])
        ck = fl(Fr(cj) / Fr(a) * Fr(w))
        for _ in range(rng.randrange(0, 4)): ck = math.nextafter(ck, rng.choice([-math.inf, math.inf]))
        one(cj, a, w, ck)
    else:              # near zero, product near overflow
        cj = math.ldexp(rng.uniform(1, 2), rng.randrange(960, 1023)) * rng.choice([-1, 1]); a = rng.uniform(0.5, 2) * rng.choice([-1, 1]); w = rng.uniform(0.5, 2.5) * rng.choice([-1, 1])
        ckx = Fr(cj) / Fr(a) * Fr(w); ck = fl(ckx)
        if not math.isfinite(ck): ck = math.copysign(1e308, ck)
        for _ in range(rng.randrange(0, 4)): ck = math.nextafter(ck, rng.choice([-1e308, 1e308]))
        one(cj, a, w, ck)
print(stats)
# the author's two corners
tiny = TINY; cj = 3 * tiny; q = cj / 2; w = math.ldexp(1.0, 1000); ck = math.ldexp(3.0, -75)
cost = fl(Fr(ck) - Fr(q) * Fr(w)); print("subnormal corner: q", q.hex(), "cost", cost.hex(), "T", threshold(q, w).hex(), "relative", math.ldexp(abs(q * w), -53).hex(), "caught", abs(cost) <= threshold(q, w))
q = 1.7976931348623157e308; w = 1 + 2.0 ** -52; ck = 1e308
cost = fl(Fr(ck) - Fr(q) * Fr(w)); print("overflow corner: cost", cost, "T", threshold(q, w), "the brief's threshold", math.ldexp(abs(q * w), -53), "kept", abs(cost) > threshold(q, w))
