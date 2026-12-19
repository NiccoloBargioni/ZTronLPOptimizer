"""B: quotientUpward never below the exact quotient, at most one double above nearest;
and the remainder-exactness claim of eliminate (|q*a| >= 2^-968 and q not subnormal)."""
import sys, random, math
sys.path.insert(0, '/private/tmp/claude-501/s/496794050816/scratchpad/review/CUT-05.10/work')
from port import *
from fractions import Fraction as F

rng = random.Random(7)


def rv(lo, hi):
    return rng.uniform(0.5, 1) * 2.0 ** rng.randint(lo, hi) if rng.random() < 0.8 else \
        (1 + rng.randint(0, 2 ** 52 - 1) * 2.0 ** -52) * 2.0 ** rng.randint(lo, hi)


bad_q = bad_rem = n_rem = 0
for t in range(120000):
    c = rng.randrange(6)
    if c == 0: x, y = rv(-1074, 1023), rv(-1074, 1023)
    elif c == 1: x, y = rv(-1074, -900), rv(-200, 200)
    elif c == 2: x, y = rv(-1074, -1000), rv(-60, 60)
    elif c == 3: x, y = 5e-324 * rng.randint(1, 100), rv(-60, 100)
    elif c == 4: x, y = rv(-990, -940), rv(-60, 60)
    else: x, y = rv(-1022, -960), rv(-1074, -1000)
    if not (math.isfinite(x) and math.isfinite(y)) or y == 0:
        continue
    q = quotient_upward(x, y)
    if not math.isfinite(q):
        continue
    exact = F(x) / F(y)
    near = x / y
    if F(q) < exact or not (q == near or q == nextup(near)):
        bad_q += 1
        if bad_q < 5: print('quotientUpward', x.hex(), y.hex(), q.hex(), near.hex())
    # remainder claim, both signs of the divisor
    for s in (1.0, -1.0):
        a = s * y
        qh = x / a
        if abs(qh * a) >= THR and not is_subnormal(qh) and qh != 0:
            n_rem += 1
            r = ap(x, -qh, a)
            if F(r) != F(x) - F(qh) * F(a):
                bad_rem += 1
                if bad_rem < 5: print('remainder not exact', x.hex(), a.hex())
        else:
            # u covers the rounding: |exact - r| <= 2^-1074
            r = ap(x, -qh, a)
            if abs(F(r) - (F(x) - F(qh) * F(a))) > F(TINY)/2:
                print('u insufficient', x.hex(), a.hex())
print('quotient violations', bad_q, 'remainder checks', n_rem, 'violations', bad_rem)
