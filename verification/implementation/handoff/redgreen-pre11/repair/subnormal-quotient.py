"""Exact arithmetic for the branch of repair A that the Lean proof does not model: a
quotient q = fl(cj / a) that is subnormal (or underflows to 0) is rounded by up to half the
smallest subnormal, 2^-1075, whatever its size. Claim checked: where the exact cost
ck - cj*w/a is 0, |fl(ck - q*w)| <= fl(2^-1074 * (|w| / 2)), the threshold the code uses there.
Also counted: how many of the same cases the threshold 2^-53 * fl(|q*w|) would keep."""
import math, random
from fractions import Fraction as Fr
def fl(x): return x.numerator / x.denominator          # correctly rounded
tiny = math.ldexp(1.0, -1074)
rng = random.Random(7)
bad = kept_by_relative = cases = 0
for it in range(100000):
    m = rng.randrange(1, 2**10) * rng.choice([-1, 1])
    s = rng.randrange(1, 6)
    k = rng.randrange(0, 40)                              # cj = m * 2^(k-1074): subnormal or just above
    t = rng.randrange(1, 2**10) * rng.choice([-1, 1])
    e = rng.randrange(900, 1000)
    cj = math.ldexp(m, k - 1074); a = math.ldexp(1.0, s); w = math.ldexp(t, e)
    q = cj / a
    if abs(q) >= 2.2250738585072014e-308: continue        # a normal quotient: the theorem's case
    ck_exact = Fr(cj) * Fr(w) / Fr(a)
    ck = fl(ck_exact)
    if Fr(ck) != ck_exact or math.isinf(ck): continue     # the exact cost must be 0
    cases += 1
    cost = fl(Fr(ck) - Fr(q) * Fr(w))
    if not abs(cost) <= tiny * (abs(w) / 2): bad += 1
    if not abs(cost) <= math.ldexp(abs(q * w), -53): kept_by_relative += 1
print("cases with a subnormal quotient and an exact cost of 0:", cases)
print("not caught by 2^-1075 * |w|:", bad)
print("not caught by 2^-53 * fl(|q*w|):", kept_by_relative)
cj = 3 * tiny; q = cj / 2; w = math.ldexp(1.0, 1000); ck = math.ldexp(3.0, -75)
cost = fl(Fr(ck) - Fr(q) * Fr(w))
print("example: q", q.hex(), "cost", cost.hex(), "relative threshold", math.ldexp(abs(q * w), -53).hex(), "absolute threshold", (tiny * (w / 2)).hex())
