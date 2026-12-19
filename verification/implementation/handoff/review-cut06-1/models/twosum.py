import random, math, sys
from fractions import Fraction as F
MAX = sys.float_info.max
def rem(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp), yp, xp
R = random.Random(7); n = 0; bad = []; ovf = 0
cands = []
for _ in range(400000):
    ex = R.randint(1018, 1023); ey = R.randint(900, 1023) if R.random() < 0.5 else R.randint(-1074, 1023)
    x = math.ldexp(1 + R.random() * (1 - 2**-52) if R.random() < .7 else R.choice([1, 2 - 2**-52, 1 + 2**-52]), ex) if ex < 1024 else MAX
    try: y = math.ldexp(1 + R.random() if R.random() < .7 else R.choice([1, 2 - 2**-52, 1.5]), ey)
    except OverflowError: y = MAX
    if not math.isfinite(x): x = MAX
    if not math.isfinite(y): y = MAX
    x *= R.choice([1, -1]); y *= R.choice([1, -1])
    for a, b in ((x, y), (y, x)):
        s = a + b
        if not math.isfinite(s): ovf += 1; continue
        n += 1
        r, yp, xp = rem(a, b, s)
        if not (math.isfinite(r) and F(r) == F(a) + F(b) - F(s)):
            bad.append((a.hex(), b.hex(), s.hex(), yp, xp, r))
# subnormal range
for _ in range(200000):
    a = math.ldexp(R.random(), R.randint(-1080, -1000)) * R.choice([1,-1]); b = math.ldexp(R.random(), R.randint(-1080, -900)) * R.choice([1,-1])
    s = a + b; r, _, _ = rem(a, b, s); n += 1
    if F(r) != F(a) + F(b) - F(s): bad.append((a.hex(), b.hex()))
print("pairs", n, "sum overflowed (skipped)", ovf, "not exact/not finite", len(bad)); print(bad[:5])
# what happens when the sum overflows or an operand is not finite
for a, b in ((MAX, MAX), (MAX, -MAX*0+MAX/2**53), (float('inf'), 1.0), (1.0, float('inf')), (float('inf'), float('-inf')), (float('nan'), 1.0)):
    s = a + b; print(a, b, s, rem(a, b, s)[0])
