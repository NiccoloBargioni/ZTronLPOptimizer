import random, math, struct
from fractions import Fraction as F
M = 1.7976931348623157e308
def sr(x, y, s):
    yp = s - x; xp = s - yp
    return (x - xp) + (y - yp), yp, xp
def rnd():
    k = random.random()
    if k < 0.4: return random.choice([-1,1]) * M * random.uniform(0.5, 1.0)
    if k < 0.6: return random.choice([-1,1]) * M
    if k < 0.8: return random.choice([-1,1]) * 2.0**random.randint(960, 1023) * random.uniform(1,2)
    return random.choice([-1,1]) * 2.0**random.randint(-60, 1023) * random.uniform(1,2)
found = 0
for i in range(3000000):
    x, y = rnd(), rnd()
    if not (math.isfinite(x) and math.isfinite(y)): continue
    s = x + y
    if not math.isfinite(s): continue
    r, yp, xp = sr(x, y, s)
    if not math.isfinite(r) or F(r) != F(x) + F(y) - F(s):
        found += 1
        if found < 5: print(x.hex(), y.hex(), s.hex(), r, yp, xp)
print("spurious", found)
